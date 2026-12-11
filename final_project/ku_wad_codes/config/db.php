<?php
// D:\ xampp\htdocs\ku_wad\config\db.php

function getDbConnection() {
    $conn = @oci_connect('ku_wad', 'Admin123', 'localhost:1521/XEPDB1', 'AL32UTF8');
    if (!$conn) {
        $e = oci_error();
        die("Oracle Connection Failed: " . htmlspecialchars($e['message'] ?? 'Unknown error'));
    }
    return $conn;
}

function fetchAllRows($conn, string $sql, array $binds = []): array {
    $stmt = oci_parse($conn, $sql);
    if (!$stmt) {
        $e = oci_error($conn);
        die("SQL Parse Error: " . htmlspecialchars($e['message'] ?? 'Unknown error'));
    }

    foreach ($binds as $key => $val) {
        oci_bind_by_name($stmt, $key, $binds[$key]);
    }

    if (!oci_execute($stmt)) {
        $e = oci_error($stmt);
        oci_free_statement($stmt);
        die("SQL Execute Error: " . htmlspecialchars($e['message'] ?? 'Unknown error'));
    }

    $rows = [];
    while ($row = oci_fetch_assoc($stmt)) {
        $rows[] = $row;
    }

    oci_free_statement($stmt);
    return $rows;
}
