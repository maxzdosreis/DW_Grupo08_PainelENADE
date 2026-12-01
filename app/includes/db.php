<?php

require_once __DIR__ . '/resposta.php';

function conectar()
{
    static $pdo = null;

    if ($pdo !== null) {
        return $pdo;
    }

    $arquivoConfig = __DIR__ . '/../config/config.php';
    if (!file_exists($arquivoConfig)) {
        error_log('Arquivo app/config/config.php não encontrado. '
            . 'Copie app/config/config.example.php para app/config/config.php.');
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
        exit;
    }
    require_once $arquivoConfig;

    $porta = defined('DB_PORT') ? DB_PORT : '3306';
    $dsn = 'mysql:host=' . DB_HOST . ';port=' . $porta . ';dbname=' . DB_NAME . ';charset=' . DB_CHARSET;

    $opcoes = [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ];
    if (defined('DB_SSL') && DB_SSL) {
        // TLS (TiDB Cloud): valida o certificado com o bundle de CAs do sistema.
        $opcoes[PDO::MYSQL_ATTR_SSL_CA] = '/etc/ssl/certs/ca-certificates.crt';
        $opcoes[PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT] = true;
    }

    try {
        $pdo = new PDO($dsn, DB_USER, DB_PASS, $opcoes);
    } catch (PDOException $e) {
        error_log('Erro ao conectar no banco: ' . $e->getMessage());
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
        exit;
    }

    return $pdo;
}
