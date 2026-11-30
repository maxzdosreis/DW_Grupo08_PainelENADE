<?php

require_once __DIR__ . '/../includes/resposta.php';
require_once __DIR__ . '/../includes/db.php';
require_once __DIR__ . '/../includes/auth.php';
require_once __DIR__ . '/../includes/formatacao.php';
require_once __DIR__ . '/../includes/parametros.php';

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    header('Allow: GET');
    responder_json(['ok' => false, 'erro' => 'Método não permitido.'], 405);
    exit;
}

exigir_login();

function para_int($valor)
{
    return $valor === null ? null : (int) $valor;
}

function para_float($valor)
{
    return $valor === null ? null : (float) $valor;
}

$ofertaId = ler_inteiro_query('oferta_id');
if ($ofertaId === null || $ofertaId === false) {
    responder_422('Informe oferta_id como um número inteiro positivo.', ['oferta_id' => 'Informe um número inteiro positivo.']);
    exit;
}

try {
    $pdo = conectar();

    $stmt = $pdo->prepare(
        'SELECT id, codigo, curso, grau_academico, modalidade
         FROM oferta
         WHERE id = ?'
    );
    $stmt->execute([$ofertaId]);
    $o = $stmt->fetch();

    if (!$o) {
        responder_json(['ok' => false, 'erro' => 'Oferta não encontrada.'], 404);
        exit;
    }

    $stmt = $pdo->prepare(
        'SELECT ano, inscritos, participantes, nota_formacao_geral,
                nota_componente_especifico, conceito_continuo, conceito_faixa, origem_dado
         FROM resultado
         WHERE oferta_id = ?
         ORDER BY ano ASC'
    );
    $stmt->execute([$ofertaId]);
    $linhas = $stmt->fetchAll();
} catch (PDOException $e) {
    error_log('Erro ao buscar histórico: ' . $e->getMessage());
    responder_json(['ok' => false, 'erro' => 'Erro interno. Tente novamente.'], 500);
    exit;
}

$oferta = [
    'id' => (int) $o['id'],
    'codigo' => $o['codigo'],
    'curso' => $o['curso'],
    'grau_academico' => $o['grau_academico'],
    'modalidade' => $o['modalidade'],
    'rotulo' => montar_rotulo($o['curso'], $o['grau_academico'], $o['modalidade']),
];

$historico = [];
$oficiais = 0;
$simulados = 0;

foreach ($linhas as $r) {
    $inscritos = para_int($r['inscritos']);
    $participantes = para_int($r['participantes']);

    $participacao = null;
    if ($inscritos !== null && $inscritos > 0 && $participantes !== null) {
        $participacao = round($participantes / $inscritos * 100, 1);
    }

    if ($r['origem_dado'] === 'OFICIAL_INEP') {
        $oficiais++;
    } else {
        $simulados++;
    }

    $historico[] = [
        'ano' => (int) $r['ano'],
        'inscritos' => $inscritos,
        'participantes' => $participantes,
        'participacao' => $participacao,
        'nota_formacao_geral' => para_float($r['nota_formacao_geral']),
        'nota_componente_especifico' => para_float($r['nota_componente_especifico']),
        'conceito_continuo' => para_float($r['conceito_continuo']),
        'conceito_faixa' => $r['conceito_faixa'],
        'origem_dado' => $r['origem_dado'],
    ];
}

$total = count($historico);

$resumo = [
    'total_edicoes' => $total,
    'primeiro_ano' => $total > 0 ? $historico[0]['ano'] : null,
    'ultimo_ano' => $total > 0 ? $historico[$total - 1]['ano'] : null,
    'oficiais' => $oficiais,
    'simulados' => $simulados,
];

$serieLimitada = $total <= 1;
$mensagem = null;
if ($total === 1) {
    $mensagem = 'Esta oferta possui apenas uma edição publicada. A série histórica é limitada.';
} elseif ($total === 0) {
    $mensagem = 'Sem dados para esta oferta.';
}

responder_json([
    'ok' => true,
    'oferta' => $oferta,
    'historico' => $historico,
    'resumo' => $resumo,
    'serie_limitada' => $serieLimitada,
    'mensagem' => $mensagem,
]);
