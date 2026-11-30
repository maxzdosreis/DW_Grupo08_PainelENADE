<?php

if (PHP_SAPI !== 'cli') {
    exit("Execute pela linha de comando.\n");
}

$raiz = dirname(__DIR__);

if (!extension_loaded('pdo_mysql')) {
    fwrite(STDERR, "Extensão pdo_mysql não carregada. Use: php -d extension=pdo_mysql scripts/verificar_anexos.php\n");
    exit(2);
}
if (!is_file($raiz . '/app/config/config.php')) {
    fwrite(STDERR, "app/config/config.php não encontrado.\n");
    exit(2);
}

require_once $raiz . '/app/includes/db.php';
require_once $raiz . '/app/includes/uploads.php';

$concluido = false;
register_shutdown_function(function () use (&$concluido) {
    if (!$concluido) {
        exit(2);
    }
});

try {
    $pdo = conectar();
    $linhas = $pdo->query('SELECT id, anexo_nome_original, anexo_arquivo FROM acao ORDER BY id')->fetchAll();
} catch (Throwable $e) {
    fwrite(STDERR, 'Erro ao consultar o banco: ' . $e->getMessage() . "\n");
    exit(2);
}

$pasta = realpath(caminho_uploads());
if ($pasta === false) {
    fwrite(STDERR, "Pasta app/uploads/ não encontrada.\n");
    exit(2);
}

$padraoAceito = '/^[A-Za-z0-9_][A-Za-z0-9_.-]*\.(pdf|png|jpg|jpeg)$/i';
$a = $b = $c = $d = [];
$referenciados = [];

foreach ($linhas as $l) {
    $arq = $l['anexo_arquivo'];
    $nome = $l['anexo_nome_original'];
    $temArq = $arq !== null && $arq !== '';
    $temNome = $nome !== null && $nome !== '';

    if ($temArq !== $temNome || ($arq === '' ) || ($nome === '')) {
        $c[] = 'ação #' . $l['id'] . ': anexo_nome_original=' . var_export($nome, true)
            . ' anexo_arquivo=' . var_export($arq, true);
    }
    if (!$temArq) {
        continue;
    }

    $suspeito = strpbrk($arq, "/\\\0") !== false || strpos($arq, '..') !== false
        || preg_match($padraoAceito, $arq) !== 1;
    if ($suspeito) {
        $d[] = 'ação #' . $l['id'] . ': ' . addcslashes($arq, "\0..\37");
        continue;
    }

    $referenciados[$arq] = true;
    $caminho = caminho_seguro_upload($arq);
    if ($caminho === null || !file_exists($caminho)) {
        $a[] = 'ação #' . $l['id'] . ': ' . $arq;
    }
}

foreach (scandir($pasta) as $f) {
    if ($f === '.' || $f === '..' || $f === '.gitkeep' || $f === '.htaccess') {
        continue;
    }
    if (!isset($referenciados[$f])) {
        $b[] = $f . (is_dir($pasta . DIRECTORY_SEPARATOR . $f) ? ' (diretório)' : '');
    }
}

$cats = [
    'A' => ['Ações com anexo_arquivo sem o arquivo em app/uploads/', $a],
    'B' => ['Arquivos em app/uploads/ sem nenhuma ação', $b],
    'C' => ['Ações com apenas uma das colunas de anexo preenchida', $c],
    'D' => ['Valores suspeitos em anexo_arquivo', $d],
];

$total = 0;
$resumo = [];
foreach ($cats as $k => [$titulo, $itens]) {
    $n = count($itens);
    $total += $n;
    $resumo[] = $k . '=' . $n;
    echo $k . ') ' . $titulo . ': ' . ($n === 0 ? 'OK' : $n) . "\n";
    foreach ($itens as $i) {
        echo '   - ' . $i . "\n";
    }
}

$concluido = true;
echo $total === 0
    ? "RESULTADO: OK\n"
    : 'RESULTADO: ' . $total . ' problema(s) (' . implode(', ', $resumo) . ")\n";
exit($total === 0 ? 0 : 1);
