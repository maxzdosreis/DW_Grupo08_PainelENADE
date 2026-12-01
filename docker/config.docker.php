<?php

// Configuracao do banco para os containers: valores vindos de variaveis de ambiente.
define('DB_HOST', getenv('DB_HOST') ?: 'db');
define('DB_NAME', getenv('DB_NAME') ?: 'painel_enade');
define('DB_USER', getenv('DB_USER') ?: 'painel');
define('DB_PASS', getenv('DB_PASSWORD') !== false ? getenv('DB_PASSWORD') : '');
define('DB_CHARSET', 'utf8mb4');
// TiDB Cloud: DB_PORT=4000 e DB_SSL=1 (TLS obrigatorio).
define('DB_PORT', getenv('DB_PORT') ?: '3306');
define('DB_SSL', getenv('DB_SSL') === '1');
