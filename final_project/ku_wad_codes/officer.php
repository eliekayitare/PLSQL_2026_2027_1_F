<?php
// D:\xampp\htdocs\ku_wad\officer.php
session_start();

if (!isset($_SESSION['user_id'])) {
    header('Location: login.php');
    exit;
}

require_once __DIR__ . '/config/db.php';

$conn = getDbConnection();

$allowedViews = [
    'my_tasks' => 'My Assigned Tasks',
    'report'   => 'Task & Waste Collection Report'
];

$activeView = $_GET['view'] ?? 'my_tasks';
if (!array_key_exists($activeView, $allowedViews)) {
    $activeView = 'my_tasks';
}

$actionMsg = '';
$errorMsg  = '';

$selectedOfficerId = (int)($_POST['filter_officer_id'] ?? ($_GET['officer_id'] ?? 0));

// Delegate task completion to PL/SQL (kuwad_core.complete_task)
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['complete_task'])) {
    $taskId      = (int)($_POST['task_id'] ?? 0);
    $collectedKg = (float)($_POST['collected_kg'] ?? 0);

    if ($taskId <= 0) {
        $errorMsg = 'Please enter a valid Task ID.';
    } else {
        $sql = "BEGIN
                    kuwad_core.complete_task(
                        p_task_id      => :tid,
                        p_collected_kg => :kg
                    );
                END;";
        $stmt = oci_parse($conn, $sql);

        oci_bind_by_name($stmt, ':tid', $taskId, -1, SQLT_INT);
        oci_bind_by_name($stmt, ':kg', $collectedKg);

        if (@oci_execute($stmt)) {
            $actionMsg = 'Task #' . htmlspecialchars((string)$taskId) .
                         ' marked COMPLETED with ' . htmlspecialchars((string)$collectedKg) . ' kg collected.';
        } else {
            $e = oci_error($stmt);
            $errorMsg = 'Complete failed: ' . htmlspecialchars($e['message'] ?? 'Unknown Oracle error');
        }
        oci_free_statement($stmt);
    }
}

$officersList = fetchAllRows($conn, "
    SELECT user_id, full_name
    FROM users
    WHERE UPPER(role) = 'OFFICER'
    ORDER BY full_name ASC
");

$rows = [];

switch ($activeView) {
    case 'my_tasks':
        if ($selectedOfficerId > 0) {
            $rows = fetchAllRows($conn, "
                SELECT task_id, report_id, officer_id, officer_name,
                       task_status, report_status, waste_category,
                       severity_level, collected_kg, cell_name, district_name
                FROM vw_report_operations
                WHERE officer_id = :oid
                ORDER BY task_id DESC NULLS LAST, report_id DESC
            ", [':oid' => $selectedOfficerId]);
        } else {
            $rows = fetchAllRows($conn, "
                SELECT task_id, report_id, officer_id, officer_name,
                       task_status, report_status, waste_category,
                       severity_level, collected_kg, cell_name, district_name
                FROM vw_report_operations
                WHERE task_id IS NOT NULL OR officer_id IS NOT NULL
                ORDER BY task_id DESC NULLS LAST, report_id DESC
            ");
        }
        break;

    case 'report':
        if ($selectedOfficerId > 0) {
            $rows = fetchAllRows($conn, "
                SELECT officer_id, officer_name, role, is_active,
                       total_tasks, assigned_tasks, in_progress_tasks,
                       completed_tasks, total_collected_kg, avg_kg_per_completed_task
                FROM vw_officer_performance
                WHERE officer_id = :oid
                ORDER BY officer_id ASC
            ", [':oid' => $selectedOfficerId]);
        } else {
            $rows = fetchAllRows($conn, "
                SELECT officer_id, officer_name, role, is_active,
                       total_tasks, assigned_tasks, in_progress_tasks,
                       completed_tasks, total_collected_kg, avg_kg_per_completed_task
                FROM vw_officer_performance
                ORDER BY total_collected_kg DESC
            ");
        }
        break;
}

oci_close($conn);
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>KU_WAD — Officer Dashboard</title>
    <style>
        body {
            background-image: url("kigali.jpg");
            background-size: cover;
            background-position: center;
            background-repeat: no-repeat;
            font-family: Arial, Helvetica, sans-serif;
            margin: 0;
            padding: 15px;
        }
        .div1 {
            color: #0b3954;
            width: 100%;
            margin: 0 auto 20px auto;
            padding: 18px 15px;
            background: rgba(137, 168, 189, 0.95);
            text-align: center;
            border-radius: 16px;
        }
        .div1 h1 { margin: 0 0 6px 0; }
        .div2 { color: #111; font-size: 0.95rem; }
        .layout {
            display: flex;
            gap: 20px;
            align-items: flex-start;
            flex-wrap: wrap;
        }
        .div4 {
            background: rgba(137, 168, 189, 0.95);
            padding: 16px;
            border-radius: 12px;
            min-width: 210px;
            display: flex;
            flex-direction: column;
            gap: 10px;
        }
        .div4 a {
            text-decoration: none;
            color: #083b66;
            font-weight: bold;
            padding: 6px 10px;
            border-radius: 8px;
        }
        .div4 a:hover {
            background: rgba(255, 255, 255, 0.45);
        }
        .div5 {
            background: rgba(255, 255, 255, 0.95);
            padding: 16px;
            border-radius: 12px;
            flex: 1;
            min-width: 300px;
            overflow-x: auto;
        }
        .msg-ok { color: #14532d; font-weight: bold; }
        .msg-err { color: #7f1d1d; font-weight: bold; }
        .div6 {
            background: rgba(137, 168, 189, 0.95);
            text-align: center;
            padding: 12px;
            border-radius: 12px;
            margin-top: 20px;
        }
    </style>
</head>
<body>
<form action="" method="POST">
    <div class="div1">
        <h1>KU_WAD</h1>
        <div class="div2">Kigali &amp; Urban Waste Collection &amp; Drainage Protection</div>
        <h2>Welcome Back, <?= htmlspecialchars((string)($_SESSION['full_name'] ?? 'Officer')) ?></h2>
    </div>

    <div class="layout">
        <div class="div4">
            <a href="?view=my_tasks">GET_YOUR_TASK</a>
            <a href="?view=report">REPORT</a>
            <a href="logout.php">LOGOUT</a>
        </div>

        <div class="div5">
            <h3><?= htmlspecialchars($allowedViews[$activeView]) ?></h3>

            <?php if ($actionMsg !== ''): ?>
                <p class="msg-ok"><?= $actionMsg ?></p>
            <?php endif; ?>
            <?php if ($errorMsg !== ''): ?>
                <p class="msg-err"><?= $errorMsg ?></p>
            <?php endif; ?>

            <label for="filter_officer_id">Filter by Officer:</label>
            <select id="filter_officer_id" name="filter_officer_id">
                <option value="0">-- All Officers --</option>
                <?php foreach ($officersList as $off):
                    $sel = ((int)$off['USER_ID'] === $selectedOfficerId) ? 'selected' : '';
                ?>
                    <option value="<?= (int)$off['USER_ID'] ?>" <?= $sel ?>>
                        <?= htmlspecialchars((string)$off['FULL_NAME']) ?>
                    </option>
                <?php endforeach; ?>
            </select>
            <input type="submit" name="apply_filter" value="Filter"><br><br>

            <?php if ($activeView === 'my_tasks'): ?>
                <label for="task_id">Task ID:</label>
                <input type="number" id="task_id" name="task_id" min="1">
                <label for="collected_kg">Collected (kg):</label>
                <input type="number" id="collected_kg" step="0.01" name="collected_kg">
                <input type="submit" name="complete_task" value="Complete Task"><br><br>
            <?php endif; ?>

            <?php if (empty($rows)): ?>
                <p>No records found.</p>
            <?php else: ?>
                <table border="1" cellpadding="6" cellspacing="0" width="100%">
                    <tr>
                        <?php foreach (array_keys($rows[0]) as $colName): ?>
                            <th><?= htmlspecialchars((string)$colName) ?></th>
                        <?php endforeach; ?>
                    </tr>
                    <?php foreach ($rows as $r): ?>
                        <tr>
                            <?php foreach ($r as $val): ?>
                                <td><?= htmlspecialchars((string)($val ?? '')) ?></td>
                            <?php endforeach; ?>
                        </tr>
                    <?php endforeach; ?>
                </table>
            <?php endif; ?>
        </div>
    </div>

    <div class="div6">
        <footer>
            <p>&copy; <?= date('Y') ?> KU_WAD. All rights reserved.</p>
        </footer>
    </div>
</form>
</body>
</html>