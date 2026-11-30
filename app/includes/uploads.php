<?php

function caminho_uploads()
{
    return __DIR__ . '/../uploads';
}

function caminho_seguro_upload(string $nomeArmazenado): ?string
{
    if ($nomeArmazenado === '' || strpos($nomeArmazenado, "\0") !== false) {
        return null;
    }
    if (strpbrk($nomeArmazenado, '/\\') !== false || strpos($nomeArmazenado, '..') !== false) {
        return null;
    }

    $nome = basename($nomeArmazenado);
    if ($nome === '' || $nome !== $nomeArmazenado || $nome[0] === '.') {
        return null;
    }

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

// DECISÃO DO PROJETO: ao excluir uma ação (ou substituir/remover seu anexo), o arquivo físico
// em app/uploads/ também é apagado, exceto se outra ação ainda o referenciar (a checagem é
// feita por quem chama). Só apaga dentro de app/uploads/, via caminho_seguro_upload().
// Ver README, seção 7.
function remover_arquivo_upload(string $nomeArmazenado): bool
{
    $caminho = caminho_seguro_upload($nomeArmazenado);
    if ($caminho === null || !is_file($caminho)) {
        return false;
    }
    return @unlink($caminho);
}

function ler_remover_anexo(array $corpo): array
{
    $valor = $corpo['remover_anexo'] ?? null;

    if ($valor === null || $valor === false || $valor === 0) {
        return [null, false];
    }
    if ($valor === true || $valor === 1) {
        return [null, true];
    }
    if (is_string($valor)) {
        $texto = strtolower(trim($valor));
        if ($texto === '' || $texto === '0' || $texto === 'false') {
            return [null, false];
        }
        if ($texto === '1' || $texto === 'true') {
            return [null, true];
        }
    }
    return ['Opção inválida para remover o anexo.', false];
}

const ANEXO_TAMANHO_MAX = 2 * 1024 * 1024;

const ANEXO_EXTENSOES = [
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' => 'image/jpeg',
    'jpeg' => 'image/jpeg',
];

const MSG_ANEXO_TIPO = 'O anexo deve ser um arquivo PDF, PNG, JPG ou JPEG.';
const MSG_ANEXO_TAMANHO = 'O anexo deve ter no máximo 2 MB.';
const MSG_ANEXO_VAZIO = 'O arquivo enviado está vazio.';
const MSG_ANEXO_FALHA = 'Não foi possível enviar o arquivo. Tente novamente.';
const MSG_ANEXO_VARIOS = 'Envie apenas um arquivo por ação.';
const MSG_ANEXO_CONFLITO = 'Escolha substituir ou remover o anexo, não as duas coisas.';

function garantir_pasta_uploads(): bool
{
    $pasta = caminho_uploads();
    if (!is_dir($pasta) && !@mkdir($pasta, 0755, true) && !is_dir($pasta)) {
        return false;
    }
    return is_writable($pasta);
}

function extensao_do_nome(string $nome): string
{
    $base = basename(str_replace('\\', '/', $nome));
    $pos = strrpos($base, '.');
    return $pos === false ? '' : strtolower(substr($base, $pos + 1));
}

function sanitizar_nome_original(string $nome, string $ext): string
{
    if (preg_match('//u', $nome) !== 1) {
        $nome = preg_replace('/[^\x20-\x7E]/', '', $nome);
    }

    $nome = basename(str_replace('\\', '/', $nome));
    $nome = preg_replace('/[\x00-\x1F\x7F]|[\x{0080}-\x{009F}\x{2028}\x{2029}]/u', '', $nome);
    $nome = trim($nome);

    $pos = strrpos($nome, '.');
    $radical = $pos === false ? $nome : substr($nome, 0, $pos);
    $sufixo = $pos === false ? '' : substr($nome, $pos);
    $radical = trim($radical);
    if ($radical === '' || $sufixo === '') {
        return 'anexo.' . $ext;
    }

    $limite = 255 - preg_match_all('/./su', $sufixo);
    if ($limite < 1) {
        return 'anexo.' . $ext;
    }
    preg_match('/^.{0,' . $limite . '}/su', $radical, $m);
    return $m[0] . $sufixo;
}

function gerar_nome_armazenado(string $ext): string
{
    for ($i = 0; $i < 10; $i++) {
        $nome = 'acao_' . bin2hex(random_bytes(8)) . '.' . strtolower($ext);
        $caminho = caminho_seguro_upload($nome);
        if ($caminho !== null && !file_exists($caminho)) {
            return $nome;
        }
    }
    throw new RuntimeException('Não foi possível gerar um nome de arquivo livre.');
}

function processar_upload_anexo(array $arquivoPhp): array
{
    $codigo = $arquivoPhp['error'] ?? UPLOAD_ERR_NO_FILE;

    if (is_array($codigo) || is_array($arquivoPhp['name'] ?? null) || is_array($arquivoPhp['tmp_name'] ?? null)) {
        return [MSG_ANEXO_VARIOS, null];
    }
    if ($codigo === UPLOAD_ERR_NO_FILE) {
        return [null, null];
    }
    if ($codigo === UPLOAD_ERR_INI_SIZE || $codigo === UPLOAD_ERR_FORM_SIZE) {
        return [MSG_ANEXO_TAMANHO, null];
    }
    if ($codigo !== UPLOAD_ERR_OK) {
        return [MSG_ANEXO_FALHA, null];
    }

    $nomeCliente = (string) ($arquivoPhp['name'] ?? '');
    $tmp = (string) ($arquivoPhp['tmp_name'] ?? '');
    if ($tmp === '' || !is_uploaded_file($tmp)) {
        return [MSG_ANEXO_FALHA, null];
    }

    $ext = extensao_do_nome($nomeCliente);
    if (!isset(ANEXO_EXTENSOES[$ext])) {
        return [MSG_ANEXO_TIPO, null];
    }

    clearstatcache(true, $tmp);
    $tamanho = filesize($tmp);
    if ($tamanho === false) {
        return [MSG_ANEXO_FALHA, null];
    }
    if ($tamanho === 0) {
        return [MSG_ANEXO_VAZIO, null];
    }
    if ($tamanho > ANEXO_TAMANHO_MAX) {
        return [MSG_ANEXO_TAMANHO, null];
    }

    if (class_exists('finfo')) {
        $mime = (new finfo(FILEINFO_MIME_TYPE))->file($tmp);
        if ($mime !== ANEXO_EXTENSOES[$ext]) {
            return [MSG_ANEXO_TIPO, null];
        }
    }

    return [null, [
        'nome_original' => sanitizar_nome_original($nomeCliente, $ext),
        'extensao' => $ext,
        'tmp' => $tmp,
    ]];
}

function salvar_upload_anexo(array $dados): string
{
    if (!garantir_pasta_uploads()) {
        throw new RuntimeException('Pasta de uploads inexistente ou sem permissão de escrita.');
    }

    $nome = gerar_nome_armazenado($dados['extensao']);
    $destino = caminho_seguro_upload($nome);
    if ($destino === null || !move_uploaded_file($dados['tmp'], $destino)) {
        throw new RuntimeException('Falha ao mover o arquivo enviado para a pasta de uploads.');
    }
    @chmod($destino, 0644);

    return $nome;
}

function bytes_de_ini(string $valor): int
{
    $valor = trim($valor);
    $numero = (int) $valor;
    $unidade = strtolower(substr($valor, -1));
    if ($unidade === 'g') {
        $numero *= 1024 * 1024 * 1024;
    } elseif ($unidade === 'm') {
        $numero *= 1024 * 1024;
    } elseif ($unidade === 'k') {
        $numero *= 1024;
    }
    return $numero;
}

function limite_post_excedido(): bool
{
    $tipo = strtolower($_SERVER['CONTENT_TYPE'] ?? '');
    if (strpos($tipo, 'application/json') === 0) {
        return false;
    }
    $limite = bytes_de_ini((string) ini_get('post_max_size'));
    $tamanho = (int) ($_SERVER['CONTENT_LENGTH'] ?? 0);
    return $limite > 0 && $tamanho > $limite && !$_POST && !$_FILES;
}
