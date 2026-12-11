<?php
// D:\xampp\htdocs\ku_wad\index.php
session_start();

if (!isset($_SESSION['user_id']) || strtoupper((string)($_SESSION['role'] ?? '')) !== 'ADMIN') {
    header('Location: login.php');
    exit;
}

require_once __DIR__ . '/config/db.php';

$conn = getDbConnection();

$allowedViews = [
    'requests'  => 'Requested Collections',
    'completed' => 'Completed Tasks',
    'pending'   => 'Pending Tasks',
    'officers'  => 'Officers',
    'assigned'  => 'Assigned Tasks',
    'users'     => 'Users',
    'reports'   => 'Reports'
];

$activeView = $_GET['view'] ?? 'requests';
if (!array_key_exists($activeView, $allowedViews)) {
    $activeView = 'requests';
}

$actionMsg = '';
$errorMsg  = '';

// Delegate task assignment to PL/SQL (kuwad_core.assign_task)
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['assign_task'])) {
    $reportId  = (int)($_POST['report_id'] ?? 0);
    $officerId = (int)($_POST['officer_id'] ?? 0);

    if ($reportId <= 0 || $officerId <= 0) {
        $errorMsg = 'Please enter a Report ID and choose an Officer.';
    } else {
        $sql = "BEGIN
                    kuwad_core.assign_task(
                        p_report_id  => :rid,
                        p_officer_id => :oid,
                        p_task_id    => :tid
                    );
                END;";
        $stmt = oci_parse($conn, $sql);
        $newTaskId = 0;

        oci_bind_by_name($stmt, ':rid', $reportId, -1, SQLT_INT);
        oci_bind_by_name($stmt, ':oid', $officerId, -1, SQLT_INT);
        oci_bind_by_name($stmt, ':tid', $newTaskId, 32, SQLT_INT);

        if (@oci_execute($stmt)) {
            $actionMsg = 'Report #' . htmlspecialchars((string)$reportId) .
                         ' assigned to Officer #' . htmlspecialchars((string)$officerId) .
                         ' (Task #' . htmlspecialchars((string)$newTaskId) . ').';
        } else {
            $e = oci_error($stmt);
            $errorMsg = 'Assign failed: ' . htmlspecialchars($e['message'] ?? 'Unknown Oracle error');
        }
        oci_free_statement($stmt);
    }
}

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
                         ' completed (' . htmlspecialchars((string)$collectedKg) . ' kg).';
        } else {
            $e = oci_error($stmt);
            $errorMsg = 'Complete failed: ' . htmlspecialchars($e['message'] ?? 'Unknown Oracle error');
        }
        oci_free_statement($stmt);
    }
}

$rows = [];
$officersList = [];

switch ($activeView) {
    case 'requests':
        $rows = fetchAllRows($conn, "
            SELECT report_id, reporter_name, reporter_phone, waste_category,
                   severity_level, report_status, cell_name, sector_name, district_name
            FROM vw_report_operations
            ORDER BY report_id DESC
        ");

        $officersList = fetchAllRows($conn, "
            SELECT user_id, full_name
            FROM users
            WHERE UPPER(role) = 'OFFICER' AND NVL(is_active, 'Y') = 'Y'
            ORDER BY full_name ASC
        ");
        break;

    case 'completed':
        $rows = fetchAllRows($conn, "
            SELECT task_id, report_id, officer_id, officer_name,
                   task_status, report_status, collected_kg,
                   waste_category, cell_name, district_name
            FROM vw_report_operations
            WHERE UPPER(NVL(task_status, '')) = 'COMPLETED'
               OR UPPER(NVL(report_status, '')) = 'RESOLVED'
            ORDER BY task_id DESC NULLS LAST, report_id DESC
        ");
        break;

    case 'pending':
        $rows = fetchAllRows($conn, "
            SELECT report_id, reporter_name, reporter_phone, waste_category,
                   severity_level, report_status, task_status,
                   cell_name, sector_name, district_name
            FROM vw_report_operations
            WHERE UPPER(NVL(report_status, 'OPEN')) <> 'RESOLVED'
            ORDER BY severity_level DESC, report_id DESC
        ");
        break;

    case 'officers':
        $rows = fetchAllRows($conn, "
            SELECT officer_id, officer_name, role, is_active,
                   total_tasks, assigned_tasks, in_progress_tasks,
                   completed_tasks, total_collected_kg
            FROM vw_officer_performance
            ORDER BY total_collected_kg DESC
        ");
        break;

    case 'assigned':
        $rows = fetchAllRows($conn, "
            SELECT task_id, report_id, officer_id, officer_name,
                   task_status, report_status, collected_kg, waste_category
            FROM vw_report_operations
            WHERE task_id IS NOT NULL OR officer_id IS NOT NULL
            ORDER BY task_id DESC NULLS LAST, report_id DESC
        ");
        break;

    case 'users':
        $rows = fetchAllRows($conn, "
            SELECT user_id, full_name, email, role, is_active, created_at
            FROM users
            ORDER BY user_id ASC
        ");
        break;

    case 'reports':
        $rows = fetchAllRows($conn, "
            SELECT province_name, district_name, active_cells,
                   total_reports, resolved_reports, resolution_rate_pct,
                   avg_severity, blocked_drainage_reports, total_collected_kg
            FROM vw_district_waste_summary
            ORDER BY total_reports DESC
        ");
        break;
}

oci_close($conn);
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>KU_WAD — Admin Dashboard</title>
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
        <h2>Welcome Back, <?= htmlspecialchars((string)($_SESSION['full_name'] ?? 'Admin')) ?></h2>
        <a href="ai_assistant.php">Ask AI</a>
    </div>

    <div class="layout">
        <div class="div4">
            <a href="?view=requests">GET_REQUEST</a>
            <a href="?view=completed">GET_COMPLETED_TASK</a>
            <a href="?view=pending">GET_PENDING_TASK</a>
            <a href="?view=officers">GET_OFFICER</a>
            <a href="?view=assigned">ASSIGNED_TASKS</a>
            <a href="?view=users">GET_USERS</a>
            <a href="?view=reports">REPORTS</a>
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

            <?php if ($activeView === 'requests'): ?>
                <label for="report_id">Report ID:</label>
                <input type="number" id="report_id" name="report_id" min="1">
                <label for="officer_id">Officer:</label>
                <select id="officer_id" name="officer_id">
                    <option value="">-- Select Officer --</option>
                    <?php foreach ($officersList as $off): ?>
                        <option value="<?= (int)$off['USER_ID'] ?>"><?= htmlspecialchars((string)$off['FULL_NAME']) ?></option>
                    <?php endforeach; ?>
                </select>
                <input type="submit" name="assign_task" value="Assign Task"><br><br>
            <?php elseif ($activeView === 'assigned'): ?>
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