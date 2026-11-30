<?php

require_once __DIR__ . '/resposta.php';

function ler_corpo_requisicao()
{
    $tipo = strtolower($_SERVER['CONTENT_TYPE'] ?? '');

    if (strpos($tipo, 'application/json') === 0) {
        $dados = json_decode(file_get_contents('php://input'), true);
        if (!is_array($dados)) {
            responder_json(['ok' => false, 'erro' => 'Corpo da requisição inválido.'], 400);
            exit;
        }
        return $dados;
    }

    return $_POST;
}
