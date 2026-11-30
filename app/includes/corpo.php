<?php

require_once __DIR__ . '/resposta.php';

function ler_corpo_requisicao()
{
    $tipo = strtolower($_SERVER['CONTENT_TYPE'] ?? '');

    if (strpos($tipo, 'application/json') === 0) {
        $bruto = file_get_contents('php://input');
        if (trim($bruto) === '' || trim($bruto) === 'null') {
            return [];
        }
        $dados = json_decode($bruto, true);
        if (!is_array($dados)) {
            responder_json(['ok' => false, 'erro' => 'Os dados enviados são inválidos. Recarregue a página e tente novamente.'], 400);
            exit;
        }
        return $dados;
    }

    return $_POST;
}
