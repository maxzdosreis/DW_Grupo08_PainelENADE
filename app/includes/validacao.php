<?php

function texto_utf8_valido($texto)
{
    return preg_match('//u', $texto) === 1;
}

function contar_caracteres($texto)
{
    if (!texto_utf8_valido($texto)) {
        return strlen($texto);
    }
    if (strlen($texto) > 4 * 100000) {
        return PHP_INT_MAX;
    }
    return preg_match_all('/./su', $texto);
}

function tem_caractere_controle($texto)
{
    if (preg_match('/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/', $texto) === 1) {
        return true;
    }
    return preg_match('/[\x{0080}-\x{009F}]/u', $texto) === 1;
}

function tem_quebra_ou_tabulacao($texto)
{
    return preg_match('/[\r\n\t\x{0085}\x{2028}\x{2029}]/u', $texto) === 1;
}

function validar_login($dados)
{
    $erros = [];
    $limpos = [];
    $dados = is_array($dados) ? $dados : [];

    $login = $dados['login'] ?? null;
    if ($login === null) {
        $erros['login'] = 'Informe o login.';
    } elseif (!is_string($login)) {
        $erros['login'] = 'O login informado é inválido.';
    } elseif (!texto_utf8_valido($login) || tem_caractere_controle($login) || tem_quebra_ou_tabulacao($login)) {
        $erros['login'] = 'O login contém caracteres inválidos.';
    } else {
        $login = trim($login);
        if ($login === '') {
            $erros['login'] = 'Informe o login.';
        } elseif (contar_caracteres($login) > 100) {
            $erros['login'] = 'O login deve ter no máximo 100 caracteres.';
        } else {
            $limpos['login'] = $login;
        }
    }

    $senha = $dados['senha'] ?? null;
    if ($senha === null) {
        $erros['senha'] = 'Informe a senha.';
    } elseif (!is_string($senha)) {
        $erros['senha'] = 'A senha informada é inválida.';
    } elseif (trim($senha) === '') {
        $erros['senha'] = 'Informe a senha.';
    } elseif (contar_caracteres($senha) > 200) {
        $erros['senha'] = 'A senha deve ter no máximo 200 caracteres.';
    } else {
        $limpos['senha'] = $senha;
    }

    return [$erros, $limpos];
}
