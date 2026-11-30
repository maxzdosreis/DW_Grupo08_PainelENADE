<?php

require_once __DIR__ . '/formatacao.php';

function caminho_uploads()
{
    return __DIR__ . '/../uploads';
}

const COLUNAS_ACAO = 'a.id, a.oferta_id, a.titulo, a.descricao, a.situacao, a.responsavel,
                      a.prazo, a.anexo_nome_original, a.anexo_arquivo, a.criado_em';

function buscar_oferta_resumo(PDO $pdo, int $ofertaId): ?array
{
    $stmt = $pdo->prepare(
        'SELECT id, codigo, curso, grau_academico, modalidade
         FROM oferta
         WHERE id = ?'
    );
    $stmt->execute([$ofertaId]);
    $o = $stmt->fetch();

    if (!$o) {
        return null;
    }

    return [
        'id' => (int) $o['id'],
        'codigo' => $o['codigo'],
        'rotulo' => montar_rotulo($o['curso'], $o['grau_academico'], $o['modalidade']),
    ];
}

function listar_acoes_da_oferta(PDO $pdo, int $ofertaId): array
{
    $stmt = $pdo->prepare(
        'SELECT ' . COLUNAS_ACAO . '
         FROM acao a
         WHERE a.oferta_id = ?
         ORDER BY a.prazo ASC, a.id ASC'
    );
    $stmt->execute([$ofertaId]);
    return $stmt->fetchAll();
}

function buscar_acao(PDO $pdo, int $id): ?array
{
    $stmt = $pdo->prepare(
        'SELECT ' . COLUNAS_ACAO . ',
                o.codigo AS oferta_codigo, o.curso, o.grau_academico, o.modalidade
         FROM acao a
         INNER JOIN oferta o ON o.id = a.oferta_id
         WHERE a.id = ?'
    );
    $stmt->execute([$id]);
    $linha = $stmt->fetch();

    if (!$linha) {
        return null;
    }

    $linha['oferta_rotulo'] = montar_rotulo($linha['curso'], $linha['grau_academico'], $linha['modalidade']);
    return $linha;
}

function formatar_acao(array $linha): array
{
    $anexo = null;
    if ($linha['anexo_arquivo'] !== null && $linha['anexo_arquivo'] !== '') {
        $nome = basename(str_replace('\\', '/', $linha['anexo_arquivo']));
        $anexo = [
            'nome_original' => $linha['anexo_nome_original'],
            'arquivo' => $nome,
            'url' => '../uploads/' . $nome,
            'existe' => $nome !== '' && file_exists(caminho_uploads() . '/' . $nome),
        ];
    }

    $acao = [
        'id' => (int) $linha['id'],
        'oferta_id' => (int) $linha['oferta_id'],
        'titulo' => $linha['titulo'],
        'descricao' => $linha['descricao'],
        'situacao' => $linha['situacao'],
        'responsavel' => $linha['responsavel'],
        'prazo' => substr((string) $linha['prazo'], 0, 10),
        'criado_em' => $linha['criado_em'],
        'anexo' => $anexo,
    ];

    if (isset($linha['oferta_codigo'])) {
        $acao['oferta'] = [
            'id' => (int) $linha['oferta_id'],
            'codigo' => $linha['oferta_codigo'],
            'rotulo' => $linha['oferta_rotulo'],
        ];
    }

    return $acao;
}

function criar_acao(PDO $pdo, array $dados): int
{
    $stmt = $pdo->prepare(
        'INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo)
         VALUES (?, ?, ?, ?, ?, ?)'
    );
    $stmt->execute([
        $dados['oferta_id'],
        $dados['titulo'],
        $dados['descricao'],
        $dados['situacao'],
        $dados['responsavel'],
        $dados['prazo'],
    ]);
    return (int) $pdo->lastInsertId();
}

function atualizar_acao(PDO $pdo, int $id, array $dados): bool
{
    $stmt = $pdo->prepare(
        'UPDATE acao
         SET titulo = ?, descricao = ?, situacao = ?, responsavel = ?, prazo = ?
         WHERE id = ?'
    );
    return $stmt->execute([
        $dados['titulo'],
        $dados['descricao'],
        $dados['situacao'],
        $dados['responsavel'],
        $dados['prazo'],
        $id,
    ]);
}
