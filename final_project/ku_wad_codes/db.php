
<?php

function getDbConnection() {
    $conn = @oci_connect('ku_wad', 'Admin123', 'localhost:1521/XEPDB1', 'AL32UTF8');
    if (!$conn) {
        $e = oci_error();
        die("Oracle Connection Failed: " . htmlspecialchars($e['message']));
    }
    return $conn;
}
