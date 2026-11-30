<?php

ini_set('display_errors', '0');
ini_set('log_errors', '1');

set_exception_handler(function ($e) {
    error_log('Erro não tratado: ' . get_class($e) . ': ' . $e->getMessage()
        . ' em ' . $e->getFile() . ':' . $e->getLine());
    if (!headers_sent()) {
        responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
    }
});

function responder_json($dados, $status = 200)
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($dados, JSON_UNESCAPED_UNICODE);
}

function responder_422($erro, array $campos)
{
    responder_json(['ok' => false, 'erro' => $erro, 'campos' => $campos], 422);
}
