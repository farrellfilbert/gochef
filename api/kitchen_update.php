<?php
require_header();
require_once 'db_connect.php';

function require_header() {
    header("Content-Type: application/json; charset=UTF-8");
}

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}

$data = json_decode(file_get_contents("php://input"));

if (!isset($data->kitchen_id)) {
    http_response_code(400);
    echo json_encode(["message" => "kitchen_id is required."]);
    exit();
}

$kitchen_id = intval($data->kitchen_id);
$updateFields = [];
$params = [];
$types = "";

if (isset($data->name)) {
    $updateFields[] = "name = ?";
    $params[] = $data->name;
    $types .= "s";
}
if (isset($data->cuisine_type)) {
    $updateFields[] = "cuisine_type = ?";
    $params[] = $data->cuisine_type;
    $types .= "s";
}
if (isset($data->location)) {
    $updateFields[] = "location = ?";
    $params[] = $data->location;
    $types .= "s";
}
if (isset($data->avatar)) {
    $updateFields[] = "avatar = ?";
    $params[] = $data->avatar;
    $types .= "s";
}
if (isset($data->cover_image)) {
    $updateFields[] = "cover_image = ?";
    $params[] = $data->cover_image;
    $types .= "s";
}
if (isset($data->atmosphere_images)) {
    $updateFields[] = "atmosphere_images = ?";
    $params[] = $data->atmosphere_images;
    $types .= "s";
}
if (isset($data->description) || isset($data->about)) {
    $descVal = isset($data->description) ? $data->description : $data->about;
    $updateFields[] = "description = ?";
    $params[] = $descVal;
    $types .= "s";
}
if (isset($data->delivery_time)) {
    $updateFields[] = "delivery_time = ?";
    $params[] = $data->delivery_time;
    $types .= "s";
}
if (isset($data->business_hours)) {
    try {
        $pdo->exec("ALTER TABLE kitchens ADD COLUMN business_hours VARCHAR(255) DEFAULT '09:00 AM - 10:00 PM'");
    } catch (Exception $e) {}
    $updateFields[] = "business_hours = ?";
    $params[] = $data->business_hours;
    $types .= "s";
}
if (isset($data->is_open)) {
    try {
        $pdo->exec("ALTER TABLE kitchens ADD COLUMN is_open TINYINT(1) DEFAULT 1");
    } catch (Exception $e) {}
    $updateFields[] = "is_open = ?";
    $params[] = intval($data->is_open);
    $types .= "i";
}
if (isset($data->manual_override)) {
    try {
        $pdo->exec("ALTER TABLE kitchens ADD COLUMN manual_override VARCHAR(20) NOT NULL DEFAULT 'auto'");
    } catch (Exception $e) {}
    $allowedOverrides = ['auto', 'force_open', 'force_closed'];
    $overrideVal = in_array($data->manual_override, $allowedOverrides, true) ? $data->manual_override : 'auto';
    $updateFields[] = "manual_override = ?";
    $params[] = $overrideVal;
    $types .= "s";
}
if (isset($data->latitude)) {
    $updateFields[] = "latitude = ?";
    $params[] = floatval($data->latitude);
    $types .= "d";
}
if (isset($data->longitude)) {
    $updateFields[] = "longitude = ?";
    $params[] = floatval($data->longitude);
    $types .= "d";
}
if (isset($data->certificates)) {
    try {
        $pdo->exec("ALTER TABLE kitchens ADD COLUMN certificates TEXT DEFAULT NULL");
    } catch (Exception $e) {}
    $updateFields[] = "certificates = ?";
    $params[] = is_string($data->certificates) ? $data->certificates : json_encode($data->certificates);
    $types .= "s";
}
if (isset($data->bank_name)) {
    $updateFields[] = "bank_name = ?";
    $params[] = $data->bank_name;
    $types .= "s";
}
if (isset($data->bank_account_holder)) {
    $updateFields[] = "bank_account_holder = ?";
    $params[] = $data->bank_account_holder;
    $types .= "s";
}
if (isset($data->bank_account_number)) {
    $updateFields[] = "bank_account_number = ?";
    $params[] = $data->bank_account_number;
    $types .= "s";
}
if (isset($data->bank_routing_number)) {
    $updateFields[] = "bank_routing_number = ?";
    $params[] = $data->bank_routing_number;
    $types .= "s";
}
if (isset($data->stripe_account_id)) {
    $updateFields[] = "stripe_account_id = ?";
    $params[] = $data->stripe_account_id;
    $types .= "s";
}
if (isset($data->vacation_mode)) {
    $updateFields[] = "vacation_mode = ?";
    $params[] = intval($data->vacation_mode);
    $types .= "i";
}
if (isset($data->vacation_return_date)) {
    $updateFields[] = "vacation_return_date = ?";
    $params[] = $data->vacation_return_date;
    $types .= "s";
}
if (isset($data->vacation_message)) {
    $updateFields[] = "vacation_message = ?";
    $params[] = $data->vacation_message;
    $types .= "s";
}
if (isset($data->social_instagram) || isset($data->social_tiktok) || isset($data->social_facebook) || isset($data->social_website)) {
    $alterSocialCols = [
        "ALTER TABLE kitchens ADD COLUMN social_instagram VARCHAR(255) DEFAULT NULL",
        "ALTER TABLE kitchens ADD COLUMN social_tiktok VARCHAR(255) DEFAULT NULL",
        "ALTER TABLE kitchens ADD COLUMN social_facebook VARCHAR(255) DEFAULT NULL",
        "ALTER TABLE kitchens ADD COLUMN social_website VARCHAR(255) DEFAULT NULL",
    ];
    foreach ($alterSocialCols as $sqlCol) {
        try { $pdo->exec($sqlCol); } catch (Exception $e) {}
    }
}
if (isset($data->social_instagram)) {
    $updateFields[] = "social_instagram = ?";
    $params[] = trim($data->social_instagram);
    $types .= "s";
}
if (isset($data->social_tiktok)) {
    $updateFields[] = "social_tiktok = ?";
    $params[] = trim($data->social_tiktok);
    $types .= "s";
}
if (isset($data->social_facebook)) {
    $updateFields[] = "social_facebook = ?";
    $params[] = trim($data->social_facebook);
    $types .= "s";
}
if (isset($data->social_website)) {
    $updateFields[] = "social_website = ?";
    $params[] = trim($data->social_website);
    $types .= "s";
}

if (empty($updateFields)) {
    http_response_code(400);
    echo json_encode(["message" => "No fields to update."]);
    exit();
}

$params[] = $kitchen_id;
$types .= "i";

$query = "UPDATE kitchens SET " . implode(", ", $updateFields) . " WHERE id = ?";
$stmt = $pdo->prepare($query);

// Execute with params
if ($stmt->execute($params)) {
    echo json_encode(["message" => "Kitchen updated successfully.", "success" => true]);
} else {
    http_response_code(500);
    $err = $stmt->errorInfo();
    echo json_encode(["message" => "Unable to update kitchen.", "error" => $err[2], "success" => false]);
}
?>
