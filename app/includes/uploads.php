<?php

// Manipulação segura dos arquivos anexados às ações (pasta app/uploads/).
// Reutilizado pela exclusão (T21) e pelo upload (T23 em diante).

// Pasta onde ficam os anexos, montada a partir deste arquivo (sem caminho absoluto fixo).
function caminho_uploads()
{
    return __DIR__ . '/../uploads';
}

// Recebe o nome armazenado (coluna acao.anexo_arquivo) e devolve o caminho completo
// dentro da pasta de uploads, ou null se o nome não for seguro.
// Não exige que o arquivo exista (o upload também usa esta função).
function caminho_seguro_upload(string $nomeArmazenado): ?string
{
    // Rejeita vazio, bytes nulos, barras (nada de subpastas) e ".." no valor original.
    if ($nomeArmazenado === '' || strpos($nomeArmazenado, "\0") !== false) {
        return null;
    }
    if (strpbrk($nomeArmazenado, '/\\') !== false || strpos($nomeArmazenado, '..') !== false) {
        return null;
    }

    // Só o nome do arquivo, sem arquivos ocultos (começando com ".").
    $nome = basename($nomeArmazenado);
    if ($nome === '' || $nome !== $nomeArmazenado || $nome[0] === '.') {
        return null;
    }

    // O caminho final precisa estar dentro da pasta de uploads (realpath da pasta como prefixo).
    $pasta = realpath(caminho_uploads());
    if ($pasta === false) {
        return null;
    }
    $caminho = $pasta . DIRECTORY_SEPARATOR . $nome;
    if (strpos($caminho, $pasta . DIRECTORY_SEPARATOR) !== 0) {
        return null;
    }

    return $caminho;
}

// Apaga um arquivo da pasta de uploads. Devolve true somente se ele foi de fato apagado.
function remover_arquivo_upload(string $nomeArmazenado): bool
{
    $caminho = caminho_seguro_upload($nomeArmazenado);
    if ($caminho === null || !is_file($caminho)) {
        return false;
    }
    return @unlink($caminho);
}
