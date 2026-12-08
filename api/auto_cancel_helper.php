<?php
// auto_cancel_helper.php
// Automatically cancels pending orders and clears cart items left longer than 3 hours.

function autoCancelExpiredCartAndOrders(PDO $pdo): void {
    static $alreadyRan = false;
    if ($alreadyRan) {
        return;
    }
    $alreadyRan = true;

    try {
        // 1. Auto-remove cart items left in a foodie's cart for >= 3 hours
        $pdo->exec("
            DELETE cia FROM cart_item_addons cia
            JOIN cart_items ci ON cia.cart_item_id = ci.id
            WHERE ci.created_at < DATE_SUB(NOW(), INTERVAL 3 HOUR)
        ");
    } catch (Exception $e) {}

    try {
        $pdo->exec("DELETE FROM cart_items WHERE created_at < DATE_SUB(NOW(), INTERVAL 3 HOUR)");
    } catch (Exception $e) {}

    try {
        // 2. Ensure created_at column exists on orders, then auto-cancel pending meals >= 3 hours
        try {
            $pdo->exec("ALTER TABLE orders ADD COLUMN created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP");
        } catch (Exception $e) {}

        $pdo->exec("
            UPDATE orders
            SET status = 'cancelled',
                notes = TRIM(CONCAT(COALESCE(notes, ''), ' [Auto-cancelled after 3 hours]'))
            WHERE LOWER(COALESCE(status, '')) IN ('pending', 'pending_payment')
              AND created_at IS NOT NULL
              AND TIMESTAMPDIFF(SECOND, created_at, NOW()) >= 10800
        ");
    } catch (Exception $e) {}
}
