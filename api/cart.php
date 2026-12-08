<?php
header('Content-Type: application/json');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}

require_once 'db_connect.php';
require_once 'auto_cancel_helper.php';
autoCancelExpiredCartAndOrders($pdo);

$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    // Get cart for user
    if (!isset($_GET['user_id'])) {
        echo json_encode(['success' => false, 'error' => 'user_id required']);
        exit;
    }
    $user_id = intval($_GET['user_id']);

    $stmt = $pdo->prepare("
        SELECT ci.id as cart_item_id, ci.quantity, ci.notes, 
               mi.id as menu_item_id, mi.name, mi.price, mi.image, mi.prep_time, COALESCE(mi.is_available, 1) as is_available,
               k.name as kitchen_name, k.avatar as kitchen_avatar, k.id as kitchen_id
        FROM cart_items ci
        JOIN menu_items mi ON ci.menu_item_id = mi.id
        JOIN kitchens k ON mi.kitchen_id = k.id
        WHERE ci.user_id = ?
        ORDER BY ci.created_at DESC
    ");
    $stmt->execute([$user_id]);
    $items = $stmt->fetchAll();

    // Get addons for each cart item
    foreach ($items as &$item) {
        $stmt2 = $pdo->prepare("
            SELECT ma.name, ma.price 
            FROM cart_item_addons cia 
            JOIN menu_addons ma ON cia.addon_id = ma.id 
            WHERE cia.cart_item_id = ?
        ");
        $stmt2->execute([$item['cart_item_id']]);
        $item['addons'] = $stmt2->fetchAll();
    }

    echo json_encode(['success' => true, 'data' => $items]);

} elseif ($method === 'POST') {
    // Add item to cart or clear cart
    $input = json_decode(file_get_contents('php://input'), true) ?: [];
    $user_id = intval($input['user_id'] ?? $_GET['user_id'] ?? 0);
    $clear_all = !empty($input['clear_all']) || !empty($_GET['clear_all']) || (($input['action'] ?? '') === 'clear');

    if ($clear_all && $user_id) {
        $stmtAddons = $pdo->prepare("DELETE FROM cart_item_addons WHERE cart_item_id IN (SELECT id FROM cart_items WHERE user_id = ?)");
        try { $stmtAddons->execute([$user_id]); } catch (Exception $e) {}

        $stmt = $pdo->prepare("DELETE FROM cart_items WHERE user_id = ?");
        $stmt->execute([$user_id]);
        echo json_encode(['success' => true, 'message' => 'Cart cleared']);
        exit;
    }

    $menu_item_id = intval($input['menu_item_id'] ?? 0);
    $quantity = intval($input['quantity'] ?? 1);
    $notes = $input['notes'] ?? '';
    $addon_ids = $input['addon_ids'] ?? [];

    if (!$user_id || !$menu_item_id) {
        echo json_encode(['success' => false, 'error' => 'user_id and menu_item_id required']);
        exit;
    }

    // Verify item is available / in stock
    $stockCheck = $pdo->prepare("SELECT name, is_available FROM menu_items WHERE id = ?");
    $stockCheck->execute([$menu_item_id]);
    $dish = $stockCheck->fetch();
    if ($dish && isset($dish['is_available']) && ($dish['is_available'] === 0 || $dish['is_available'] === '0')) {
        echo json_encode(['success' => false, 'error' => '"' . $dish['name'] . '" is currently out of stock']);
        exit;
    }


    // Check if item already in cart
    $stmt = $pdo->prepare("SELECT id, quantity FROM cart_items WHERE user_id = ? AND menu_item_id = ?");
    $stmt->execute([$user_id, $menu_item_id]);
    $existing = $stmt->fetch();

    if ($existing) {
        // Update quantity
        $stmt = $pdo->prepare("UPDATE cart_items SET quantity = quantity + ? WHERE id = ?");
        $stmt->execute([$quantity, $existing['id']]);
        $cart_item_id = $existing['id'];
    } else {
        // Insert new
        $stmt = $pdo->prepare("INSERT INTO cart_items (user_id, menu_item_id, quantity, notes) VALUES (?, ?, ?, ?)");
        $stmt->execute([$user_id, $menu_item_id, $quantity, $notes]);
        $cart_item_id = $pdo->lastInsertId();
    }

    // Add addons
    if (!empty($addon_ids)) {
        $stmt = $pdo->prepare("INSERT INTO cart_item_addons (cart_item_id, addon_id) VALUES (?, ?)");
        foreach ($addon_ids as $addon_id) {
            $stmt->execute([$cart_item_id, intval($addon_id)]);
        }
    }

    echo json_encode(['success' => true, 'cart_item_id' => $cart_item_id]);

} elseif ($method === 'DELETE') {
    // Remove item from cart or clear entire cart
    $raw_input = file_get_contents('php://input');
    $input = json_decode($raw_input, true) ?: [];
    $cart_item_id = intval($input['cart_item_id'] ?? $_GET['cart_item_id'] ?? 0);
    $user_id = intval($input['user_id'] ?? $_GET['user_id'] ?? 0);
    $clear_all = !empty($input['clear_all']) || !empty($_GET['clear_all']) || (!empty($user_id) && !$cart_item_id);

    if ($clear_all && $user_id) {
        // Also remove associated addons first to maintain integrity
        $stmtAddons = $pdo->prepare("DELETE FROM cart_item_addons WHERE cart_item_id IN (SELECT id FROM cart_items WHERE user_id = ?)");
        try {
            $stmtAddons->execute([$user_id]);
        } catch (Exception $e) {}

        $stmt = $pdo->prepare("DELETE FROM cart_items WHERE user_id = ?");
        $stmt->execute([$user_id]);
        echo json_encode(['success' => true, 'message' => 'Cart cleared']);
        exit;
    }

    if (!$cart_item_id) {
        echo json_encode(['success' => false, 'error' => 'cart_item_id or user_id required']);
        exit;
    }

    // Delete associated addons first
    try {
        $pdo->prepare("DELETE FROM cart_item_addons WHERE cart_item_id = ?")->execute([$cart_item_id]);
    } catch (Exception $e) {}

    $stmt = $pdo->prepare("DELETE FROM cart_items WHERE id = ?");
    $stmt->execute([$cart_item_id]);

    echo json_encode(['success' => true]);

} elseif ($method === 'PUT') {
    // Update cart item quantity
    $input = json_decode(file_get_contents('php://input'), true);
    $cart_item_id = intval($input['cart_item_id'] ?? 0);
    $quantity = intval($input['quantity'] ?? 1);

    if (!$cart_item_id) {
        echo json_encode(['success' => false, 'error' => 'cart_item_id required']);
        exit;
    }

    if ($quantity <= 0) {
        $stmt = $pdo->prepare("DELETE FROM cart_items WHERE id = ?");
        $stmt->execute([$cart_item_id]);
    } else {
        $stmt = $pdo->prepare("UPDATE cart_items SET quantity = ? WHERE id = ?");
        $stmt->execute([$quantity, $cart_item_id]);
    }

    echo json_encode(['success' => true]);
}
?>
