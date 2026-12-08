<?php
require_once 'db_connect.php';
require_once 'auto_cancel_helper.php';
autoCancelExpiredCartAndOrders($pdo);
require_once 'email_helper.php';

function parseKitchenTimeMinutes($str) {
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

function isWithinKitchenHours($hoursStr, $scheduledTime = null) {
    $hoursStr = trim((string)$hoursStr);
    if ($hoursStr === '') return true;
    $parts = preg_split('/\s*[-–—]\s*|\s+to\s+/i', $hoursStr);
    if (count($parts) !== 2) return true;
    $startMin = parseKitchenTimeMinutes($parts[0]);
    $endMin = parseKitchenTimeMinutes($parts[1]);
    if ($startMin === null || $endMin === null) return true;

    if (!empty($scheduledTime)) {
        $targetMin = parseKitchenTimeMinutes($scheduledTime);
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

$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'POST') {
    $input = json_decode(file_get_contents('php://input'), true);
    
    $user_id = intval($input['user_id'] ?? 0);
    $address_id = intval($input['address_id'] ?? 0);
    $kitchen_id = intval($input['kitchen_id'] ?? 0);
    $notes = $input['notes'] ?? '';
    
    // New fields
    $order_type = $input['order_type'] ?? 'delivery';
    $dine_in_date = $input['dine_in_date'] ?? null;
    $dine_in_time = $input['dine_in_time'] ?? null;
    $promo_code = $input['promo_code'] ?? null;

    if (!$user_id) {
        echo json_encode(['success' => false, 'error' => 'user_id required']);
        exit;
    }

    if (!$kitchen_id) {
        echo json_encode(['success' => false, 'error' => 'kitchen_id required']);
        exit;
    }

    try {
        // Get cart items for specific kitchen (with availability and chef info)
        $stmt = $pdo->prepare("
            SELECT ci.*, mi.name, mi.price, mi.image, COALESCE(mi.is_available, 1) as is_available,
                   k.name as kitchen_name, k.avatar as kitchen_avatar, k.id as kitchen_id, k.user_id as chef_user_id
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
            $withinHours = isWithinKitchenHours($hoursStr, $dine_in_time);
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

        // Verify that all items are currently in stock / available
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
        $total = 0;
        $itemsCount = 0;
        foreach ($cartItems as $item) {
            $subtotal = $item['price'] * $item['quantity'];
            // Add addon prices
            $addonStmt = $pdo->prepare("SELECT SUM(ma.price) as addon_total FROM cart_item_addons cia JOIN menu_addons ma ON cia.addon_id = ma.id WHERE cia.cart_item_id = ?");
            $addonStmt->execute([$item['id']]);
            $addonTotal = $addonStmt->fetchColumn() ?? 0;
            $subtotal += $addonTotal * $item['quantity'];
            $total += $subtotal;
            $itemsCount += $item['quantity'];
        }

        // Get delivery address (only if not dine-in)
        $deliveryAddress = '';
        if ($address_id && $order_type !== 'dine_in') {
            $stmt = $pdo->prepare("SELECT address FROM addresses WHERE id = ? AND user_id = ?");
            $stmt->execute([$address_id, $user_id]);
            $deliveryAddress = $stmt->fetchColumn() ?: '';
        }

        // Handle Promo Code
        $discountAmount = 0;
        if (!empty($promo_code)) {
            $promoStmt = $pdo->prepare("SELECT discount_percent FROM promotions WHERE code = ? AND is_active = 1");
            $promoStmt->execute([$promo_code]);
            $discountPercent = $promoStmt->fetchColumn();
            
            if ($discountPercent) {
                $discountAmount = ($total * $discountPercent) / 100;
                $total -= $discountAmount;
            } else {
                $promo_code = null; // Invalid promo
            }
        }

        // Create order ID
        $orderId = 'ORD-' . date('Y') . '-' . str_pad(rand(1, 9999), 4, '0', STR_PAD_LEFT);

        // Get kitchen name & chef info
        $kitchenName = $cartItems[0]['kitchen_name'] ?? 'Kitchen';
        $kitchenAvatar = $cartItems[0]['kitchen_avatar'] ?? $cartItems[0]['image'] ?? 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500';
        $chefUserId = $cartItems[0]['chef_user_id'] ?? null;
        $status = 'Pending';

        // Ensure orders table has all columns
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN order_type VARCHAR(50) DEFAULT 'delivery'");
        } catch (Exception $e) {}
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN dine_in_date VARCHAR(50) DEFAULT NULL");
        } catch (Exception $e) {}
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN dine_in_time VARCHAR(50) DEFAULT NULL");
        } catch (Exception $e) {}
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN discount_amount DECIMAL(10,2) DEFAULT 0.00");
        } catch (Exception $e) {}
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN promo_code VARCHAR(50) DEFAULT NULL");
        } catch (Exception $e) {}
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN delivery_address TEXT DEFAULT NULL");
        } catch (Exception $e) {}

        // Insert order
        $stmt = $pdo->prepare("INSERT INTO orders (id, user_id, kitchen_id, kitchen_name, order_date, order_type, dine_in_date, dine_in_time, discount_amount, promo_code, status, total_amount, items_count, avatar, delivery_address, notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)");
        $stmt->execute([
            $orderId, $user_id, $kitchen_id, $kitchenName,
            gmdate('Y-m-d\TH:i:s\Z'), $order_type, $dine_in_date, $dine_in_time, $discountAmount, $promo_code, $status, $total, $itemsCount,
            $kitchenAvatar, $deliveryAddress, $notes
        ]);

        // Insert order items & build email summary HTML
        $itemsHtml = '';
        $itemStmt = $pdo->prepare("INSERT INTO order_items (order_id, name, options, quantity, price) VALUES (?, ?, ?, ?, ?)");
        foreach ($cartItems as $item) {
            // Get addons for this cart item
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

            // Calculate final price per item (base + addons)
            $addonTotal = 0;
            foreach ($addons as $a) {
                $addonTotal += $a['price'];
            }
            $finalPrice = $item['price'] + $addonTotal;
            
            $itemStmt->execute([$orderId, $item['name'], $optionsString, $item['quantity'], $finalPrice]);

            $itemsHtml .= "<div style='padding:6px 0; border-bottom:1px solid #282A3A; font-size:13px; color:#ffffff;'>";
            $itemsHtml .= "<strong>" . intval($item['quantity']) . "x</strong> " . htmlspecialchars($item['name']);
            if (!empty($optionsString)) {
                $itemsHtml .= "<br><span style='font-size:11px; color:#8E92A4;'>" . htmlspecialchars($optionsString) . "</span>";
            }
            $itemsHtml .= "<span style='float:right; color:#22C55E; font-weight:bold;'>$" . number_format($finalPrice * $item['quantity'], 2) . "</span>";
            $itemsHtml .= "</div>";
        }

        // Clear cart items for this kitchen only
        $pdo->prepare("
            DELETE ci FROM cart_items ci
            JOIN menu_items mi ON ci.menu_item_id = mi.id
            WHERE ci.user_id = ? AND mi.kitchen_id = ?
        ")->execute([$user_id, $kitchen_id]);

        // Customer Details
        $custStmt = $pdo->prepare("SELECT name, email, phone FROM users WHERE id = ?");
        $custStmt->execute([$user_id]);
        $customer = $custStmt->fetch(PDO::FETCH_ASSOC) ?: [];
        $customerName = $customer['name'] ?? 'Customer';
        $customerEmail = $customer['email'] ?? '';

        // Chef Details
        $chefEmail = '';
        $chefName = 'Chef';
        if ($chefUserId) {
            $chefStmt = $pdo->prepare("SELECT name, email FROM users WHERE id = ?");
            $chefStmt->execute([$chefUserId]);
            $chef = $chefStmt->fetch(PDO::FETCH_ASSOC);
            if ($chef) {
                $chefName = $chef['name'] ?? 'Chef';
                $chefEmail = $chef['email'] ?? '';
            }
        }

        // In-App Notification: Customer
        $pdo->prepare("INSERT INTO notifications (user_id, title, message, type) VALUES (?, ?, ?, 'order')")->execute([
            $user_id,
            'Order Confirmed! 🎉',
            "Your order $orderId from $kitchenName has been confirmed."
        ]);

        // In-App Notification: Chef (Kitchen Owner)
        if ($chefUserId) {
            $pdo->prepare("INSERT INTO notifications (user_id, title, message, type) VALUES (?, ?, ?, 'order')")->execute([
                $chefUserId,
                'New Order Received! 🍳',
                "New order $orderId from $customerName ($itemsCount items, $" . number_format($total, 2) . "). Tap to accept and prepare."
            ]);
        }

        // Email: Customer
        if (!empty($customerEmail)) {
            $detailsHtml = "<p style='margin:0; font-size:13px; color:#A0A5B5;'>Type: <strong>" . strtoupper($order_type) . "</strong>" . ($deliveryAddress ? "<br>Address: " . htmlspecialchars($deliveryAddress) : "") . "</p>";
            @sendOrderNotificationEmail(
                $customerEmail,
                $customerName,
                "GoChef Order Confirmation - $orderId",
                "Your Order is Confirmed!",
                "Thank you for ordering with GoChef. Your chef has received the order and will begin preparing it shortly.",
                $orderId,
                $kitchenName,
                $itemsHtml,
                $total,
                $detailsHtml
            );
        }

        // Email: Chef
        if (!empty($chefEmail)) {
            $chefDetailsHtml = "<p style='margin:0; font-size:13px; color:#A0A5B5;'>Customer: <strong>" . htmlspecialchars($customerName) . "</strong> (" . htmlspecialchars($customer['phone'] ?? '-') . ")<br>Type: <strong>" . strtoupper($order_type) . "</strong>" . ($deliveryAddress ? "<br>Delivery Address: " . htmlspecialchars($deliveryAddress) : "") . "</p>";
            @sendOrderNotificationEmail(
                $chefEmail,
                $chefName,
                "New Order Received: $orderId - GoChef",
                "New Order Received!",
                "A customer just placed a new order for your kitchen. Please review the details below and prepare their meal.",
                $orderId,
                $kitchenName,
                $itemsHtml,
                $total,
                $chefDetailsHtml
            );
        }

        echo json_encode([
            'success' => true,
            'order_id' => $orderId,
            'kitchen_id' => $kitchen_id,
            'total' => $total,
            'discount' => $discountAmount,
            'items_count' => $itemsCount,
            'kitchen_name' => $kitchenName,
            'kitchen_avatar' => $kitchenAvatar,
            'status' => $status
        ]);
    } catch (Exception $e) {
        echo json_encode(['success' => false, 'error' => $e->getMessage()]);
    }
}
?>
