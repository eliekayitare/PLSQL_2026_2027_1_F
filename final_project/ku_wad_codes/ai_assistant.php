<?php
// D:\xampp\htdocs\ku_wad\ai_assistant.php
require_once __DIR__ . '/config/db.php';

if (session_status() === PHP_SESSION_NONE) {
    session_start();
}

if (!isset($_SESSION['user_id'])) {
    http_response_code(403);
    exit('Unauthorized');
}

$conn = getDbConnection();

function runScalar($conn, $sql, $binds = []) {
    $stmt = @oci_parse($conn, $sql);
    if (!$stmt) return 0;
    foreach ($binds as $k => $v) {
        @oci_bind_by_name($stmt, $k, $binds[$k]);
    }
    if (!@oci_execute($stmt)) {
        @oci_free_statement($stmt);
        return 0;
    }
    $row = oci_fetch_array($stmt, OCI_NUM);
    oci_free_statement($stmt);
    return $row ? $row[0] : 0;
}

function runRows($conn, $sql, $binds = []) {
    $stmt = @oci_parse($conn, $sql);
    if (!$stmt) return [];
    foreach ($binds as $k => $v) {
        @oci_bind_by_name($stmt, $k, $binds[$k]);
    }
    if (!@oci_execute($stmt)) {
        @oci_free_statement($stmt);
        return [];
    }
    $rows = [];
    while ($r = oci_fetch_assoc($stmt)) $rows[] = $r;
    oci_free_statement($stmt);
    return $rows;
}

function isModelRefusal($text) {
    $lower = strtolower(trim($text));
    $needles = [
        "don't have",
        "do not have",
        "cannot provide",
        "can't provide",
        "not provided",
        "no information",
        "no specific information",
        "incorrect data"
    ];
    foreach ($needles as $needle) {
        if (strpos($lower, $needle) !== false) {
            return true;
        }
    }
    return false;
}

function askOllama($question, $facts, $fallback) {
    if (!function_exists('curl_init')) return $fallback;

    $payload = json_encode([
        "model"    => "llama3.2:1b",
        "stream"   => false,
        "messages" => [
            [
                "role"    => "system",
                "content" => "You are KU_WAD AI. Answer in 2 short sentences using ONLY the provided Oracle facts. Always state the exact numbers or cell/officer names present in the facts."
            ],
            [
                "role"    => "user",
                "content" => "Oracle Facts:\n" . $facts . "\n\nQuestion: " . $question
            ]
        ]
    ]);

    $ch = curl_init("http://localhost:11434/api/chat");
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_HTTPHEADER     => ["Content-Type: application/json"],
        CURLOPT_POSTFIELDS     => $payload,
        CURLOPT_CONNECTTIMEOUT => 3,
        CURLOPT_TIMEOUT        => 45
    ]);

    $res  = curl_exec($ch);
    $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($res !== false && $code === 200) {
        $data = json_decode($res, true);
        $reply = trim($data['message']['content'] ?? '');
        if ($reply !== '') {
            if (isModelRefusal($reply) && trim($fallback) !== '') {
                return nl2br(htmlspecialchars(trim($fallback)));
            }
            return nl2br(htmlspecialchars($reply));
        }
    }
    return nl2br(htmlspecialchars(trim($fallback)));
}

function extractOfficerNameFilter($q) {
    $stop = [
        'many', 'task', 'tasks', 'officer', 'officers', 'done', 'completed',
        'complete', 'assigned', 'work', 'worked', 'what', 'which', 'how',
        'has', 'have', 'had', 'for', 'the', 'with', 'show', 'list', 'by',
        'performance', 'top', 'active', 'count', 'number', 'total', 'open',
        'resolved', 'kg', 'collected'
    ];
    if (preg_match_all('/\b[a-z]{3,}\b/', $q, $matches)) {
        foreach ($matches[0] as $word) {
            if (!in_array($word, $stop, true)) {
                return $word;
            }
        }
    }
    return '';
}

function detectCategoryFilter($q) {
    $map = [
        'BLOCKED_DRAINAGE' => ['drainage', 'blocked', 'flood'],
        'ILLEGAL_DUMPING'  => ['dumping', 'illegal', 'dump'],
        'OVERFLOWING_BIN'  => ['overflow', 'overflowing', 'bin'],
        'MISSED_PICKUP'    => ['missed', 'pickup', 'pick']
    ];
    foreach ($map as $cat => $keywords) {
        foreach ($keywords as $kw) {
            if (strpos($q, $kw) !== false) {
                return $cat;
            }
        }
    }
    return '';
}

$question = trim($_POST['question'] ?? $_GET['q'] ?? '');
$answer   = '';
$bars     = [];

if ($question !== '') {
    $q = strtolower($question);

    $total = runScalar($conn, "SELECT COUNT(*) FROM waste_reports");
    $open  = runScalar($conn, "SELECT COUNT(*) FROM waste_reports WHERE UPPER(status) = 'OPEN'");
    $done  = runScalar($conn, "SELECT COUNT(*) FROM collection_tasks WHERE UPPER(task_status) IN ('COMPLETED', 'RESOLVED')");
    $kg    = runScalar($conn, "SELECT NVL(SUM(collected_kg), 0) FROM collection_tasks WHERE UPPER(task_status) IN ('COMPLETED', 'RESOLVED')");

    $predTotalKg = runScalar($conn, "SELECT ROUND(NVL(SUM(predicted_qty_kg), 0), 2) FROM waste_predictions");
    $predRows    = runScalar($conn, "SELECT COUNT(*) FROM waste_predictions");

    $facts = "Total reports: $total, Open reports: $open, Completed tasks: $done, Total collected: {$kg} kg, Forecast rows: $predRows, Total predicted waste: {$predTotalKg} kg.";

    $isOfficerAsk = (
        strpos($q, 'officer') !== false ||
        strpos($q, 'task') !== false ||
        strpos($q, 'done') !== false ||
        strpos($q, 'completed') !== false ||
        strpos($q, 'eric') !== false
    );

    $isCellOrCategoryAsk = (
        strpos($q, 'cell') !== false ||
        strpos($q, 'drainage') !== false ||
        strpos($q, 'blocked') !== false ||
        strpos($q, 'dumping') !== false ||
        strpos($q, 'overflow') !== false ||
        strpos($q, 'pickup') !== false ||
        strpos($q, 'category') !== false ||
        strpos($q, 'waste') !== false
    );

    if (strpos($q, 'predict') !== false || strpos($q, 'forecast') !== false) {
        $rows = runRows($conn, "
            SELECT TO_CHAR(forecast_month, 'YYYY-MM') || ' (' || model_name || ')' AS LABEL,
                   ROUND(SUM(predicted_qty_kg), 2) AS VAL
            FROM waste_predictions
            GROUP BY forecast_month, model_name
            ORDER BY forecast_month, model_name
        ");
        foreach ($rows as $r) {
            $bars[] = ['label' => $r['LABEL'], 'val' => (float)$r['VAL'], 'unit' => ' kg'];
        }
        $answer = askOllama(
            $question,
            $facts . " Breakdown is by month and model (ARIMA_HIGH_RISK vs LINEAR_TREND).",
            "Predicted waste across $predRows forecast rows totals {$predTotalKg} kg."
        );

    } elseif (strpos($q, 'district') !== false) {
        $rows = runRows($conn, "
            SELECT d.district_name AS LABEL, COUNT(r.report_id) AS VAL
            FROM districts d
            LEFT JOIN sectors s ON s.district_id = d.district_id
            LEFT JOIN cells c ON c.sector_id = s.sector_id
            LEFT JOIN waste_reports r ON r.cell_id = c.cell_id
            GROUP BY d.district_name ORDER BY VAL DESC
        ");
        foreach ($rows as $r) $bars[] = ['label' => $r['LABEL'], 'val' => (float)$r['VAL'], 'unit' => ''];
        $answer = askOllama($question, $facts, "Reports grouped by Kigali district.");

    } elseif ($isOfficerAsk) {
        $nameFilter = extractOfficerNameFilter($q);
        $whereName = '';
        $binds = [];
        if ($nameFilter !== '') {
            $whereName = " AND LOWER(u.full_name) LIKE :name_like ";
            $binds[':name_like'] = '%' . $nameFilter . '%';
        }

        $rows = runRows($conn, "
            SELECT
                u.full_name AS OFFICER_NAME,
                COUNT(t.task_id) AS TOTAL_TASKS,
                SUM(CASE WHEN UPPER(t.task_status) IN ('COMPLETED', 'RESOLVED') THEN 1 ELSE 0 END) AS COMPLETED_TASKS,
                NVL(SUM(CASE WHEN UPPER(t.task_status) IN ('COMPLETED', 'RESOLVED') THEN t.collected_kg ELSE 0 END), 0) AS COLLECTED_KG
            FROM users u
            LEFT JOIN collection_tasks t ON u.user_id = t.assigned_officer
            WHERE UPPER(u.role) = 'OFFICER'
            {$whereName}
            GROUP BY u.full_name
            ORDER BY COMPLETED_TASKS DESC, COLLECTED_KG DESC, u.full_name ASC
            FETCH FIRST 8 ROWS ONLY
        ", $binds);

        $detailParts = [];
        foreach ($rows as $r) {
            $comp = (int)($r['COMPLETED_TASKS'] ?? 0);
            $tot  = (int)($r['TOTAL_TASKS'] ?? 0);
            $okg  = round((float)($r['COLLECTED_KG'] ?? 0), 2);
            $name = $r['OFFICER_NAME'] ?? 'Officer';

            $bars[] = [
                'label' => $name . " ({$comp}/{$tot} tasks)",
                'val'   => (float)$comp,
                'unit'  => " completed ({$okg} kg)"
            ];
            $detailParts[] = "{$name}: {$comp} completed out of {$tot} assigned tasks ({$okg} kg collected)";
        }

        $detailText = !empty($detailParts) ? implode("; ", $detailParts) . "." : "No matching officer tasks found.";
        $answer = askOllama($question, $facts . " Officer task details: " . $detailText, $detailText);

    } elseif ($isCellOrCategoryAsk) {
        $catFilter = detectCategoryFilter($q);
        $whereCat = '';
        $binds = [];
        if ($catFilter !== '') {
            $whereCat = " AND UPPER(r.waste_category) = :cat_code ";
            $binds[':cat_code'] = $catFilter;
        }

        if (strpos($q, 'cell') !== false || $catFilter !== '') {
            $rows = runRows($conn, "
                SELECT
                    NVL(c.cell_name, 'Cell ' || r.cell_id) || ' [' || NVL(r.waste_category, 'OTHER') || ']' AS LABEL,
                    COUNT(*) AS VAL
                FROM waste_reports r
                LEFT JOIN cells c ON r.cell_id = c.cell_id
                WHERE 1=1
                {$whereCat}
                GROUP BY NVL(c.cell_name, 'Cell ' || r.cell_id), r.waste_category
                ORDER BY VAL DESC, LABEL ASC
                FETCH FIRST 8 ROWS ONLY
            ", $binds);

            $cellParts = [];
            foreach ($rows as $r) {
                $cnt = (int)($r['VAL'] ?? 0);
                $lbl = $r['LABEL'] ?? 'Cell';
                $bars[] = ['label' => $lbl, 'val' => (float)$cnt, 'unit' => ' reports'];
                $cellParts[] = "{$lbl}: {$cnt} reports";
            }

            $detailText = !empty($cellParts) ? implode("; ", $cellParts) . "." : "No matching cell reports found.";
            $answer = askOllama($question, $facts . " Cell report breakdown: " . $detailText, $detailText);
        } else {
            $rows = runRows($conn, "SELECT NVL(waste_category, 'OTHER') AS LABEL, COUNT(*) AS VAL FROM waste_reports GROUP BY waste_category ORDER BY VAL DESC");
            foreach ($rows as $r) $bars[] = ['label' => $r['LABEL'], 'val' => (float)$r['VAL'], 'unit' => ''];
            $answer = askOllama($question, $facts, "Reports grouped by waste category.");
        }

    } else {
        $bars = [
        ];
        $answer = askOllama($question, $facts, "Total reports: $total ($open open). Completed tasks: $done ({$kg} kg collected).");
    }
}
oci_close($conn);
?>

<style>
    .ai-box { max-width: 720px; margin: 10px auto; padding: 16px; background: #fff; border: 1px solid #ddd; border-radius: 6px; font-family: Arial, sans-serif; color: #222; }
    .ai-top { display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; }
    .ai-badge { font-size: 12px; background: #eef4ff; color: #1d4ed8; padding: 3px 8px; border-radius: 4px; }
    .ai-form { display: flex; gap: 8px; margin-bottom: 10px; }
    .ai-form input { flex: 1; padding: 8px; border: 1px solid #ccc; border-radius: 4px; }
    .ai-form button { padding: 8px 16px; background: #1b4353; color: #fff; border: none; border-radius: 4px; cursor: pointer; }
    .ai-links { display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 14px; }
    .ai-links a { font-size: 12px; padding: 4px 10px; background: #f1f5f9; color: #333; text-decoration: none; border-radius: 4px; }
    .ai-reply { padding: 12px; background: #f8fafc; border-left: 3px solid #1b4353; margin-bottom: 14px; font-size: 14px; line-height: 1.5; }
    .bar-row { margin-bottom: 8px; font-size: 13px; }
    .bar-track { background: #e5e7eb; height: 10px; border-radius: 4px; overflow: hidden; margin-top: 3px; }
    .bar-fill { background: #1b4353; height: 100%; }
</style>

<div class="ai-box">
    <div class="ai-top">
        <strong>KU_WAD AI Assistant</strong>
        <span class="ai-badge">Ollama (llama3.2:1b)</span>
    </div>

    <form method="POST" action="?view=ai_chat" class="ai-form">
        <input type="text" name="question" value="<?= htmlspecialchars($question) ?>" placeholder="Ask about reports, districts, officers, or predictions..." required>
        <button type="submit">Ask</button>
    </form>

    <div class="ai-links">
        <a href="?view=ai_chat&q=System+summary">Summary</a>
        <a href="?view=ai_chat&q=Reports+by+district">Districts</a>
        <a href="?view=ai_chat&q=Waste+categories">Categories</a>
        <a href="?view=ai_chat&q=Officer+performance">Officers</a>
        <a href="?view=ai_chat&q=Waste+predictions">Predictions</a>
    </div>

    <?php if ($answer !== ''): ?>
        <div class="ai-reply"><?= $answer ?></div>

        <?php if (!empty($bars)): ?>
            <?php $max = max(array_column($bars, 'val') ?: [1]) ?: 1; ?>
            <?php foreach ($bars as $b): ?>
                <div class="bar-row">
                    <div><?= htmlspecialchars($b['label']) ?>: <strong><?= $b['val'] . $b['unit'] ?></strong></div>
                    <div class="bar-track">
                        <div class="bar-fill" style="width: <?= round(($b['val'] / $max) * 100) ?>%;"></div>
                    </div>
                </div>
            <?php endforeach; ?>
        <?php endif; ?>
    <?php endif; ?>
</div>