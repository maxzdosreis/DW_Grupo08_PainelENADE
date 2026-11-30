<?php

require_once __DIR__ . '/formatacao.php';
require_once __DIR__ . '/uploads.php';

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
        $nome = $linha['anexo_arquivo'];
        $caminho = caminho_seguro_upload($nome);
        $anexo = [
            'nome_original' => $linha['anexo_nome_original'],
            'arquivo' => $nome,
            'url' => $caminho !== null ? '../uploads/' . $nome : null,
            'existe' => $caminho !== null && file_exists($caminho),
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

function criar_acao(PDO $pdo, array $dados, ?string $anexoNomeOriginal = null, ?string $anexoArquivo = null): int
{
    $stmt = $pdo->prepare(
        'INSERT INTO acao (oferta_id, titulo, descricao, situacao, responsavel, prazo,
                           anexo_nome_original, anexo_arquivo)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    );
    $stmt->execute([
        $dados['oferta_id'],
        $dados['titulo'],
        $dados['descricao'],
        $dados['situacao'],
        $dados['responsavel'],
        $dados['prazo'],
        $anexoNomeOriginal,
        $anexoArquivo,
    ]);
    return (int) $pdo->lastInsertId();
}

function atualizar_acao(PDO $pdo, int $id, array $dados, $anexo = 'manter'): bool
{
    $sql = 'UPDATE acao SET titulo = ?, descricao = ?, situacao = ?, responsavel = ?, prazo = ?';
    $valores = [
        $dados['titulo'],
        $dados['descricao'],
        $dados['situacao'],
        $dados['responsavel'],
        $dados['prazo'],
    ];

    if (is_array($anexo)) {
        $sql .= ', anexo_nome_original = ?, anexo_arquivo = ?';
        $valores[] = $anexo['nome_original'];
        $valores[] = $anexo['arquivo'];
    } elseif ($anexo === 'remover') {
        $sql .= ', anexo_nome_original = NULL, anexo_arquivo = NULL';
    }

    $stmt = $pdo->prepare($sql . ' WHERE id = ?');
    $valores[] = $id;
    return $stmt->execute($valores);
}

function excluir_acao(PDO $pdo, int $id): bool
{
    $stmt = $pdo->prepare('DELETE FROM acao WHERE id = ?');
    $stmt->execute([$id]);
    return $stmt->rowCount() > 0;
}

function contar_acoes_com_arquivo(PDO $pdo, string $arquivo, int $exceto_id): int
{
    $stmt = $pdo->prepare('SELECT COUNT(*) FROM acao WHERE anexo_arquivo = ? AND id <> ?');
    $stmt->execute([$arquivo, $exceto_id]);
    return (int) $stmt->fetchColumn();
}
