<?php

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
