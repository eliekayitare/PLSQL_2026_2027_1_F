<?php

// D:\ xampp\htdocs\ku_wad\submit_report.php
require_once __DIR__ . '/config/db.php';

$conn = getDbConnection();

$successMsg = '';
$errorMsg   = '';

// Keep track of selected location across form steps
$selectedDistrictId = (int)($_POST['district_id'] ?? 0);
$selectedSectorId   = (int)($_POST['sector_id'] ?? 0);
$selectedCellId     = (int)($_POST['cell_id'] ?? 0);

// 1. Final Report Submission via KUWAD_CORE.SUBMIT_REPORT
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['submit_request'])) {
    $reporterName  = trim($_POST['name'] ?? '');
    $reporterPhone = trim($_POST['phone'] ?? '');
    $wasteCategory = trim($_POST['waste'] ?? '');
    $severityLevel = (int)($_POST['level'] ?? 0);
    $description   = trim($_POST['message'] ?? '');

    if ($reporterName === '' || $reporterPhone === '' || $selectedCellId <= 0) {
        $errorMsg = 'Please enter your full name, phone number, and select District, Sector, and Cell.';
    } else {
        $sql = "BEGIN
                    kuwad_core.submit_report(
                        p_cell_id        => :cell_id,
                        p_reporter_name  => :reporter_name,
                        p_reporter_phone => :reporter_phone,
                        p_waste_category => :waste_category,
                        p_severity_level => :severity_level,
                        p_description    => :description,
                        p_report_id      => :new_report_id
                    );
                END;";

        $stmt = oci_parse($conn, $sql);
        $newReportId = 0;

        oci_bind_by_name($stmt, ':cell_id', $selectedCellId, -1, SQLT_INT);
        oci_bind_by_name($stmt, ':reporter_name', $reporterName, 150);
        oci_bind_by_name($stmt, ':reporter_phone', $reporterPhone, 30);
        oci_bind_by_name($stmt, ':waste_category', $wasteCategory, 50);
        oci_bind_by_name($stmt, ':severity_level', $severityLevel, -1, SQLT_INT);
        oci_bind_by_name($stmt, ':description', $description, 1000);
        oci_bind_by_name($stmt, ':new_report_id', $newReportId, 32, SQLT_INT);

        if (@oci_execute($stmt)) {
            $successMsg = "Pickup / Waste report submitted successfully! Your Report ID is #" . htmlspecialchars((string)$newReportId) . ".";
        } else {
            $e = oci_error($stmt);
            $errorMsg = "Submission failed: " . htmlspecialchars($e['message'] ?? 'Unknown Oracle error');
        }

        oci_free_statement($stmt);
    }
}

// 2. Fetch Districts (sorted alphabetically)
$districts = fetchAllRows($conn, "
    SELECT district_id, province_name, district_name
    FROM districts
    ORDER BY district_name ASC
");

// 3. Fetch Sectors for the chosen District (sorted alphabetically)
$sectors = [];
if ($selectedDistrictId > 0) {
    $sectors = fetchAllRows($conn, "
        SELECT sector_id, sector_name
        FROM sectors
        WHERE district_id = :did
        ORDER BY sector_name ASC
    ", [':did' => $selectedDistrictId]);
}

// 4. Fetch Cells for the chosen Sector (sorted alphabetically)
$cells = [];
if ($selectedSectorId > 0) {
    $cells = fetchAllRows($conn, "
        SELECT cell_id, cell_name
        FROM cells
        WHERE sector_id = :sid
        ORDER BY cell_name ASC
    ", [':sid' => $selectedSectorId]);
}

oci_close($conn);
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>KU_WAD — Request Pickup / Report Waste</title>
    <style>
        body {
            background-image: url("kigali.jpg");
            background-size: cover;
            background-position: center;
            background-repeat: no-repeat;
            background-color: #dbe7f0;
            font-family: Arial, Helvetica, sans-serif;
            margin: 0;
            padding: 15px;
        }
        .div1 {
            color: #0b3954;
            width: 100%;
            max-width: 720px;
            margin: 0 auto 20px auto;
            padding: 18px 15px;
            background: rgba(137, 168, 189, 0.95);
            text-align: center;
            border-radius: 16px;
        }
        .div1 h1 { margin: 0 0 6px 0; }
        .div2 { color: #111; font-size: 0.95rem; }
        .div3 {
            background: rgba(137, 168, 189, 0.95);
            text-align: center;
            padding: 24px 20px;
            margin: 0 auto;
            width: 100%;
            max-width: 520px;
            border-radius: 12px;
            box-sizing: border-box;
        }
        label {
            font-weight: bold;
            display: inline-block;
            margin-bottom: 5px;
            color: #0b2536;
        }
        input[type="text"],
        input[type="tel"],
        select,
        textarea {
            width: 85%;
            padding: 8px 10px;
            border: 1px solid #5c7d94;
            border-radius: 6px;
            font-size: 0.95rem;
            box-sizing: border-box;
        }
        .step-btn {
            background-color: #456982;
            color: #fff;
            border: none;
            border-radius: 5px;
            padding: 6px 12px;
            margin-top: 6px;
            cursor: pointer;
            font-size: 0.85rem;
        }
        .step-btn:hover { background-color: #2f4b5e; }
        .btn {
            background-color: #236fa1;
            color: #fff;
            font-weight: bold;
            border: none;
            border-radius: 6px;
            width: 130px;
            height: 36px;
            cursor: pointer;
            font-size: 1rem;
        }
        .btn:hover { background-color: #19537a; }
        .nav-links {
            margin-top: 16px;
            display: flex;
            justify-content: center;
            gap: 30px;
        }
        .nav-links a {
            text-decoration: none;
            color: #083b66;
            font-weight: bold;
        }
        .alert-success {
            background: #dcfce7;
            color: #14532d;
            border: 1px solid #16a34a;
            padding: 10px;
            border-radius: 6px;
            margin-bottom: 15px;
            font-weight: bold;
        }
        .alert-error {
            background: #fee2e2;
            color: #7f1d1d;
            border: 1px solid #dc2626;
            padding: 10px;
            border-radius: 6px;
            margin-bottom: 15px;
            font-weight: bold;
        }
    </style>
</head>
<body>

<div class="div1">
    <h1 class="h1">KU_WAD</h1>
    <div class="div2">
        Kigali &amp; Urban Waste Collection &amp; Drainage Protection<br>
        Request Your Pickup
    </div>
</div>

<div class="div3">
    <?php if ($successMsg !== ''): ?>
        <div class="alert-success"><?= $successMsg ?></div>
    <?php endif; ?>

    <?php if ($errorMsg !== ''): ?>
        <div class="alert-error"><?= $errorMsg ?></div>
    <?php endif; ?>

    <form method="POST" action="">
        <label for="name">Full Name</label><br>
        <input type="text" id="name" name="name" value="<?= htmlspecialchars($_POST['name'] ?? '') ?>" placeholder="Enter your full name" required><br><br>

        <label for="waste">Select the type of waste / issue:</label><br>
        <select name="waste" id="waste">
            <?php
            $categories = [
                'MISSED_PICKUP'    => 'MISSED_PICKUP (Missed Waste Pickup)',
                'OVERFLOWING_BIN'  => 'OVERFLOWING_BIN (Overflowing Bin)',
                'ILLEGAL_DUMPING'  => 'ILLEGAL_DUMPING (Illegal Dumping)',
                'BLOCKED_DRAINAGE' => 'BLOCKED_DRAINAGE (Blocked Drainage)'
            ];
            $currentWaste = $_POST['waste'] ?? 'MISSED_PICKUP';
            foreach ($categories as $val => $label):
                $sel = ($currentWaste === $val) ? 'selected' : '';
            ?>
                <option value="<?= $val ?>" <?= $sel ?>><?= htmlspecialchars($label) ?></option>
            <?php endforeach; ?>
        </select><br><br>

        <label for="district">Select your District</label><br>
        <select name="district_id" id="district">
            <option value="">-- Select District --</option>
            <?php foreach ($districts as $d):
                $sel = ((int)$d['DISTRICT_ID'] === $selectedDistrictId) ? 'selected' : '';
            ?>
                <option value="<?= (int)$d['DISTRICT_ID'] ?>" <?= $sel ?>>
                    <?= htmlspecialchars($d['DISTRICT_NAME']) ?> (<?= htmlspecialchars($d['PROVINCE_NAME']) ?>)
                </option>
            <?php endforeach; ?>
        </select><br>
        <button type="submit" name="load_sectors" value="1" class="step-btn" formnovalidate>Load Sectors</button><br><br>

        <label for="sector">Select your Sector</label><br>
        <select name="sector_id" id="sector">
            <option value="">-- Select Sector --</option>
            <?php foreach ($sectors as $s):
                $sel = ((int)$s['SECTOR_ID'] === $selectedSectorId) ? 'selected' : '';
            ?>
                <option value="<?= (int)$s['SECTOR_ID'] ?>" <?= $sel ?>>
                    <?= htmlspecialchars($s['SECTOR_NAME']) ?>
                </option>
            <?php endforeach; ?>
        </select><br>
        <button type="submit" name="load_cells" value="1" class="step-btn" formnovalidate>Load Cells</button><br><br>

        <label for="cell">Select your Cell</label><br>
        <select name="cell_id" id="cell">
            <option value="">-- Select Cell --</option>
            <?php foreach ($cells as $c):
                $sel = ((int)$c['CELL_ID'] === $selectedCellId) ? 'selected' : '';
            ?>
                <option value="<?= (int)$c['CELL_ID'] ?>" <?= $sel ?>>
                    <?= htmlspecialchars($c['CELL_NAME']) ?>
                </option>
            <?php endforeach; ?>
        </select><br><br>

        <label for="phone">Phone Number</label><br>
        <input type="tel" id="phone" name="phone" value="<?= htmlspecialchars($_POST['phone'] ?? '') ?>" placeholder="Phone nbr: 07xxxxxxx" required><br><br>

        <label for="level">Severity Level (1 to 5)</label><br>
        <select name="level" id="level">
            <?php
            $currentLevel = (int)($_POST['level'] ?? 3);
            for ($i = 1; $i <= 5; $i++):
                $sel = ($currentLevel === $i) ? 'selected' : '';
            ?>
                <option value="<?= $i ?>" <?= $sel ?>><?= $i ?></option>
            <?php endfor; ?>
        </select><br><br>

        <label for="message">Description</label><br>
        <textarea id="message" name="message" rows="5" cols="40" placeholder="Write your description here..."><?= htmlspecialchars($_POST['message'] ?? '') ?></textarea><br><br>

        <input type="submit" name="submit_request" value="Request" class="btn">

        <div class="nav-links">
            <a href="Sign_in.php">Back</a>
        </div>
    </form>
</div>

</body>
</html>