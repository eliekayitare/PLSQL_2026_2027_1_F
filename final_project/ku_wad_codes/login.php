<?php
// D:\ xampp\htdocs\ku_wad\login.php
require_once __DIR__ . '/config/db.php';

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

// If already signed in, go straight to the matching dashboard
if (isset($_SESSION['user_id'])) {
    $roleUpper = strtoupper((string)($_SESSION['role'] ?? ''));
    header('Location: ' . ($roleUpper === 'ADMIN' ? 'index.php' : 'officer.php'));
    exit;
}

$error = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['button'])) {
    $email    = trim($_POST['email'] ?? '');
    $password = $_POST['password'] ?? '';

    if ($email === '' || $password === '') {
        $error = 'Please enter your email and password.';
    } else {
        $conn = getDbConnection();

        // Selecting from TABLE: USERS
        $sql  = "SELECT user_id, full_name, email, password_hash, role, is_active
                 FROM users
                 WHERE LOWER(TRIM(email)) = LOWER(:email)";
        $stmt = oci_parse($conn, $sql);
        oci_bind_by_name($stmt, ':email', $email, 200);
        oci_execute($stmt);
        $user = oci_fetch_assoc($stmt);

        oci_free_statement($stmt);
        oci_close($conn);

        $storedHash = (string)($user['PASSWORD_HASH'] ?? '');
        $passwordOk = false;

        if ($user && $storedHash !== '') {
            if (password_verify($password, $storedHash)) {
                $passwordOk = true;
            } elseif (hash_equals($storedHash, $password)) {
                // Supports plain-text test passwords if not hashed yet
                $passwordOk = true;
            }
        }

        if ($user && ($user['IS_ACTIVE'] ?? 'Y') === 'Y' && $passwordOk) {
            session_regenerate_id(true);
            $_SESSION['user_id']   = $user['USER_ID'];
            $_SESSION['full_name'] = $user['FULL_NAME'];
            $_SESSION['email']     = $user['EMAIL'];
            $_SESSION['role']      = strtoupper((string)$user['ROLE']);

            if ($_SESSION['role'] === 'ADMIN') {
                header('Location: index.php');
            } else {
                header('Location: officer.php');
            }
            exit;
        } else {
            $error = 'Invalid email, password, or inactive account.';
        }
    }
}
?>
<!DOCTYPE html>
<html lang="en">
<head>

<style>
    .div2{
    color: black;
}
body {
    background-image: url("kigali.jpg");
    background-size: cover;
    background-position: center;
    background-repeat: no-repeat;
}

.div1 {
    color: blue;
    width: 100%;
    height: 100px;
    background: #89a8bd;
    text-align: center;
    padding-top: 20px;
    border: none;
    border-radius: 20px;

}

.div3{
    padding-top: 20px;
    text-align: center;
    text-decoration: none;
    text-shadow: #89a8bd;
    width: 100%;
    font-style: oblique;
    color: #89a8bd;
    background: #89a8bd;
    width: 300px;
    margin-left: 38%;
    margin-top: 50px;
    height: 300px;
}
.div4{
    background: #000;
}

input{
width: 200px;
height: 40px;
background: #8d98a0;
border-radius: none;
}

.button{
    background: blue;
    width: 90px;
}

a{
 text-decoration: none;
      margin-top: 100px;
      gap: 70px;
      color: blue;

}

</style>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Document</title>
</head>
<body>
    <form method="POST" action="">
<div class="div1">
    <h1 class="h1">KU_WAD</h1>
    <div class="div2">Kigali & Urban Waste collection & Drainage Protection</div> <br><br>
    </div> 
    
    <div class="div3">
        <div class="div4"><h1>KU_WAD</h1></div>
        <?php if ($error !== ''): ?>
            <p style="color: red; font-style: normal; font-weight: bold; margin: 4px 0;"><?= htmlspecialchars($error) ?></p>
        <?php endif; ?>
      <input type="email" name="email" placeholder="Enter your email" required> <br><br>
        <input type="password" value="" name="password" placeholder="Enter the password" required><br><br>
        <input type="submit" value="SIGN_IN" class="button" name="button"><br><br>
        <a href="submit_report.php">Back</a>

    </div>
</form>
</body>
</html>