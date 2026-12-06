<?php
// api/create_stripe_payment_intent.php
require_once 'db_connect.php';
require_once 'config.php';

function parseStripeKitchenTimeMinutes($str) {
    $clean = strtoupper(trim($str));
    if (preg_match('/(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?/', $clean, $m)) {
        $h = intval($m[1]);
        $min = isset($m[2]) && $m[2] !== '' ? intval($m[2]) : 0;
        $meridian = $m[3] ?? '';
        if ($meridian === 'PM' && $h < 12) $h += 12;
        if ($meridian === 'AM' && $h === 12) $h = 0;
        return $h * 60 + $min;
    }
    return null;
}

function isWithinStripeKitchenHours($hoursStr, $scheduledTime = null) {
    $hoursStr = trim((string)$hoursStr);
    if ($hoursStr === '') return true;
    $parts = preg_split('/\s*[-–—]\s*|\s+to\s+/i', $hoursStr);
    if (count($parts) !== 2) return true;
    $startMin = parseStripeKitchenTimeMinutes($parts[0]);
    $endMin = parseStripeKitchenTimeMinutes($parts[1]);
    if ($startMin === null || $endMin === null) return true;

    if (!empty($scheduledTime)) {
        $targetMin = parseStripeKitchenTimeMinutes($scheduledTime);
        if ($targetMin === null) return true;
    } else {
        $pt = new DateTime('now', new DateTimeZone('America/Los_Angeles'));
        $targetMin = intval($pt->format('G')) * 60 + intval($pt->format('i'));
    }

    if ($startMin <= $endMin) {
        return $targetMin >= $startMin && $targetMin <= $endMin;
    } else {
        return $targetMin >= $startMin || $targetMin <= $endMin;
    }
}

header('Content-Type: application/json');

$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'POST') {
    $input = json_decode(file_get_contents('php://input'), true);
    
    $user_id = intval($input['user_id'] ?? 0);
    $address_id = intval($input['address_id'] ?? 0);
    $kitchen_id = intval($input['kitchen_id'] ?? 0);
    $notes = $input['notes'] ?? '';
    
    $order_type = $input['order_type'] ?? 'delivery';
    $dine_in_date = $input['dine_in_date'] ?? null;
    $dine_in_time = $input['dine_in_time'] ?? null;
    $promo_code = $input['promo_code'] ?? null;

    if (!$user_id || !$kitchen_id) {
        echo json_encode(['success' => false, 'error' => 'user_id and kitchen_id required']);
        exit;
    }

    try {
        // Get cart items for specific kitchen
        $stmt = $pdo->prepare("
            SELECT ci.*, mi.name, mi.price, mi.image, COALESCE(mi.is_available, 1) as is_available,
                   k.name as kitchen_name, k.avatar as kitchen_avatar, k.id as kitchen_id
            FROM cart_items ci
            JOIN menu_items mi ON ci.menu_item_id = mi.id
            JOIN kitchens k ON mi.kitchen_id = k.id
            WHERE ci.user_id = ? AND k.id = ?
        ");
        $stmt->execute([$user_id, $kitchen_id]);
        $cartItems = $stmt->fetchAll();

        if (empty($cartItems)) {
            echo json_encode(['success' => false, 'error' => 'Cart is empty for this kitchen']);
            exit;
        }

        // Verify that the kitchen is open and not on vacation
        $kInfo = null;
        try {
            $kStmt = $pdo->prepare("SELECT name, is_open, vacation_mode, business_hours, manual_override FROM kitchens WHERE id = ?");
            $kStmt->execute([$kitchen_id]);
            $kInfo = $kStmt->fetch();
        } catch (Exception $e) {
            $kStmt = $pdo->prepare("SELECT name, is_open, vacation_mode, business_hours FROM kitchens WHERE id = ?");
            $kStmt->execute([$kitchen_id]);
            $kInfo = $kStmt->fetch();
        }
        if ($kInfo) {
            $isOpenVal = isset($kInfo['is_open']) ? intval($kInfo['is_open']) : 1;
            $isVacation = isset($kInfo['vacation_mode']) ? intval($kInfo['vacation_mode']) : 0;
            $manualOverride = $kInfo['manual_override'] ?? 'auto';
            $hoursStr = !empty($kInfo['business_hours']) ? $kInfo['business_hours'] : '09:00 AM - 10:00 PM PST';
            $withinHours = isWithinStripeKitchenHours($hoursStr, $dine_in_time);
            $kitchenOpenNow = false;
            if ($isVacation !== 1) {
                if (!$withinHours) {
                    $kitchenOpenNow = ($manualOverride === 'force_open');
                } else {
                    $kitchenOpenNow = ($manualOverride !== 'force_closed' && $isOpenVal === 1);
                }
            }
            if (!$kitchenOpenNow) {
                echo json_encode([
                    'success' => false,
                    'error' => "You are contacting '" . $kInfo['name'] . "' outside of their business hours, please try between " . $hoursStr . "."
                ]);
                exit;
            }
        }

        // Verify all items are currently in stock
        foreach ($cartItems as $item) {
            if (isset($item['is_available']) && ($item['is_available'] === 0 || $item['is_available'] === '0')) {
                echo json_encode([
                    'success' => false,
                    'error' => '"' . $item['name'] . '" is currently out of stock. Please remove it from your cart to proceed.'
                ]);
                exit;
            }
        }

        // Calculate total
        $foodSubtotal = 0;
        $itemsCount = 0;
        
        foreach ($cartItems as $item) {
            // Add addon prices
            $addonStmt = $pdo->prepare("SELECT SUM(ma.price) as addon_total FROM cart_item_addons cia JOIN menu_addons ma ON cia.addon_id = ma.id WHERE cia.cart_item_id = ?");
            $addonStmt->execute([$item['id']]);
            $addonTotal = floatval($addonStmt->fetchColumn() ?? 0);
            
            $finalPrice = floatval($item['price']) + $addonTotal;
            $subtotal = $finalPrice * intval($item['quantity']);
            $foodSubtotal += $subtotal;
            $itemsCount += intval($item['quantity']);
        }

        // Get delivery address
        $deliveryAddress = '';
        if ($address_id && $order_type !== 'dine_in') {
            $stmt = $pdo->prepare("SELECT address FROM addresses WHERE id = ? AND user_id = ?");
            $stmt->execute([$address_id, $user_id]);
            $deliveryAddress = $stmt->fetchColumn() ?: '';
        }

        $total = $foodSubtotal;

        // Handle Promo Code
        $discountAmount = 0;
        if (!empty($promo_code)) {
            $promoStmt = $pdo->prepare("SELECT discount_percent FROM promotions WHERE code = ? AND is_active = 1");
            $promoStmt->execute([$promo_code]);
            $discountPercent = $promoStmt->fetchColumn();
            
            if ($discountPercent) {
                $discountAmount = ($total * floatval($discountPercent)) / 100.0;
                $total -= $discountAmount;
            }
        }
        
        // Add Delivery Fee if applicable
        $deliveryFee = floatval($input['delivery_fee'] ?? 4.00);
        if ($order_type === 'delivery') {
            $total += $deliveryFee;
        }

        // Add Service Fee if applicable
        $serviceFee = floatval($input['service_fee'] ?? 0.00);
        if ($serviceFee > 0) {
            $total += $serviceFee;
        }

        // Round to 2 decimals
        $total = round($total, 2);

        // Create initial pending order ID
        $orderId = 'ORD-' . date('Y') . '-' . str_pad(rand(1, 9999), 4, '0', STR_PAD_LEFT);
        $kitchenName = $cartItems[0]['kitchen_name'] ?? 'Kitchen';
        $kitchenAvatar = $cartItems[0]['kitchen_avatar'] ?? $cartItems[0]['image'] ?? '';
        $status = 'pending_payment';

        // Insert pending order
        $stmt = $pdo->prepare("INSERT INTO orders (id, user_id, kitchen_id, kitchen_name, order_date, order_type, dine_in_date, dine_in_time, discount_amount, promo_code, status, total_amount, items_count, avatar, delivery_address, notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
        $stmt->execute([
            $orderId, $user_id, $kitchen_id, $kitchenName,
            gmdate('Y-m-d\TH:i:s\Z'), $order_type, $dine_in_date, $dine_in_time, $discountAmount, $promo_code, $status, $total, $itemsCount,
            $kitchenAvatar, $deliveryAddress, $notes
        ]);

        // Insert order items
        $itemStmt = $pdo->prepare("INSERT INTO order_items (order_id, name, options, quantity, price) VALUES (?, ?, ?, ?, ?)");
        foreach ($cartItems as $item) {
            $addonStmt = $pdo->prepare("SELECT ma.name, ma.price FROM cart_item_addons cia JOIN menu_addons ma ON cia.addon_id = ma.id WHERE cia.cart_item_id = ?");
            $addonStmt->execute([$item['id']]);
            $addons = $addonStmt->fetchAll(PDO::FETCH_ASSOC);
            
            $optionsParts = [];
            if (!empty($addons)) {
                $addonNames = array_map(function($a) { return $a['name']; }, $addons);
                $optionsParts[] = "Addons: " . implode(", ", $addonNames);
            }
            if (!empty($item['notes'])) {
                $optionsParts[] = "Notes: " . $item['notes'];
            }
            $optionsString = implode(" | ", $optionsParts);

            $addonTotal = 0;
            foreach ($addons as $a) {
                $addonTotal += floatval($a['price']);
            }
            $finalPrice = floatval($item['price']) + $addonTotal;
            
            $itemStmt->execute([$orderId, $item['name'], $optionsString, $item['quantity'], $finalPrice]);
        }

        // Amount in cents for Stripe (e.g. 27.96 -> 2796)
        $amountInCents = intval(round($total * 100));

        // Call Stripe PaymentIntents API with card explicitly enabled for instant loading
        $postData = "amount=" . urlencode($amountInCents) . "&";
        $postData .= "currency=usd&";
        $postData .= "payment_method_types[0]=card&";
        $postData .= "description=" . urlencode("GoChef Order $orderId from $kitchenName") . "&";
        $postData .= "metadata[order_id]=" . urlencode($orderId) . "&";
        $postData .= "metadata[user_id]=" . urlencode(strval($user_id)) . "&";
        $postData .= "metadata[kitchen_id]=" . urlencode(strval($kitchen_id)) . "&";
        $postData .= "metadata[kitchen_name]=" . urlencode($kitchenName);

        $ch = curl_init('https://api.stripe.com/v1/payment_intents');
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_POST, true);
        curl_setopt($ch, CURLOPT_IPRESOLVE, CURL_IPRESOLVE_V4);
        curl_setopt($ch, CURLOPT_POSTFIELDS, $postData);
        curl_setopt($ch, CURLOPT_USERPWD, STRIPE_SECRET_KEY . ':');

        $response = curl_exec($ch);
        $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($httpCode == 200) {
            $intent = json_decode($response, true);
            $clientSecret = $intent['client_secret'];
            
            $domain_url = 'https://thegrubnextdoor.com';
            $payUrl = $domain_url . '/pay.php?' . http_build_query([
                'client_secret' => $clientSecret,
                'order_id' => $orderId,
                'total' => number_format($total, 2, '.', ''),
                'kitchen' => $kitchenName,
                'avatar' => $kitchenAvatar,
                'items' => $itemsCount
            ]);

            echo json_encode([
                'success' => true,
                'order_id' => $orderId,
                'client_secret' => $clientSecret,
                'publishable_key' => STRIPE_PUBLISHABLE_KEY,
                'total_amount' => $total,
                'kitchen_name' => $kitchenName,
                'kitchen_avatar' => $kitchenAvatar,
                'items_count' => $itemsCount,
                'checkout_url' => $payUrl,
                'pay_url' => $payUrl
            ]);
        } else {
            // Delete pending order on failure
            $pdo->prepare("DELETE FROM orders WHERE id = ?")->execute([$orderId]);
            $pdo->prepare("DELETE FROM order_items WHERE order_id = ?")->execute([$orderId]);
            
            echo json_encode([
                'success' => false,
                'error' => 'Failed to initialize payment with Stripe',
                'stripe_resp' => $response
            ]);
        }

    } catch (Exception $e) {
        echo json_encode(['success' => false, 'error' => $e->getMessage()]);
    }
}
?>
