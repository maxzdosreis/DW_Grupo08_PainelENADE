<?php

require_once __DIR__ . '/resposta.php';

function iniciar_sessao()
{
    if (session_status() !== PHP_SESSION_ACTIVE) {
        // Secure quando a requisicao chegou por HTTPS (direto ou via proxy,
        // ex.: Vercel -> Render). Em http local continua sem Secure.
        $https = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
            || strtolower($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
        session_set_cookie_params([
            'secure' => $https,
            'httponly' => true,
            'samesite' => 'Lax',
        ]);
        session_start();
    }
}

function usuario_logado()
{
    iniciar_sessao();
    return $_SESSION['usuario'] ?? null;
}

function exigir_login()
{
    $usuario = usuario_logado();
    if ($usuario === null) {
        responder_json([
            'ok' => false,
            'erro' => 'Sua sessão expirou. Entre novamente.',
        ], 401);
        exit;
    }
    return $usuario;
}
