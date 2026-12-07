-- =====================================================================================================
-- PAINEL DE ACOMPANHAMENTO - INVENTARIO ONLINE
-- 04_CONSULTAS_MySQL_5.7.sql  |  Consultas do painel (cards, graficos e grids)  |  Versao revisada (21/11/2026)
--
-- Compatibilidade : MySQL 5.7.7 ou superior (tambem roda no 8.x). Para o MySQL 8.4 use 03_CONSULTAS_MySQL_8.4.sql.
-- Pre-requisito   : views instaladas com 02_VIEWS_MySQL_5.7.sql.
-- Base            : Queries_a_serem_executadas.txt (curadoria do chefe). Ordem e secoes preservadas.
--
-- DIFERENCAS EM RELACAO A VERSAO 8.4 (so estas; todas as demais consultas sao identicas)
--   1. C00, C00.1 e C11 agrupam em cima de vw_inv_setor_leitura (view plana): no 5.7 a view agrupada
--      vw_inv_setor_produtos seria lida inteira (168 mil leituras) a cada consulta.
--   2. Nao existem C14-S1 e DP06-S1: usam funcao de janela (SUM() OVER ()), que o 5.7 nao tem.
--      No 5.7 a paginacao do grid de setores usa C14 + C13 (soma de pecas) e a contagem pelo proprio C14.
--   3. Desempenho: o 5.7 le a view de setores inteira a cada consulta (~0,3 s). Prefira C16-S1, que traz
--      todos os cards da Visao Geral em UMA leitura.
--
-- COMO LER ESTE ARQUIVO
--   -- [C01]      = consulta SELECIONADA pelo chefe (mesma logica e mesmo resultado; so ficou mais simples).
--   -- [C01-S1] * = SUGESTAO DE MELHORIA, logo abaixo da selecionada. NAO substitui a original: so entra
--                   no painel se o chefe aprovar. Cada sugestao diz o que ganha.
--   Toda consulta comeca com a linha "-- [CODIGO]" e termina no ";" (um bloco = uma consulta).
--
-- CONTRATO (vale para todas as consultas)
--   Entradas : @InventarioProcesso = Inventory_Id (vem do JSON do QR-Code)
--              @SubBranch          = NULL -> consolidado do projeto | N -> so a subfilial N (SubBranch_Id)
--   Saida    : as duas primeiras colunas sao Inventory_Id e SubBranch_Id.
--              Cards e graficos: SubBranch_Id = escopo pedido (NULL = consolidado).
--              Grids de linhas : SubBranch_Id = subfilial REAL da linha.
--   Subfilial: C22-S1 diz se o inventario consolida por projeto (usar @SubBranch = NULL e esconder o seletor)
--              ou separa por subfilial (mostrar o seletor com C17-S1 e passar a escolhida em @SubBranch).
--
-- COMO USAR
--   1. Instale as views (02_VIEWS_MySQL_5.7.sql).
--   2. Abra a conexao em utf8mb4 (recomendado: SET NAMES utf8mb4;). As views entregam todo texto com collation
--      fixa, entao as consultas comparam texto (@Status, @Busca...) sem CONVERT/COLLATE e em qualquer collation
--      de conexao (testado com e sem SET NAMES).
--   3. Ajuste as variaveis abaixo e rode UMA consulta por vez.
--   LIMIT/OFFSET nao aceitam variavel em SQL puro: troque os numeros no texto (OFFSET = (pagina - 1) x tamanho).
-- =====================================================================================================

USE datasite_inventario;

SET NAMES utf8mb4;

SET @InventarioProcesso = 72930;   -- Inventory_Id (vem do JSON do QR-Code)
SET @SubBranch          = NULL;    -- NULL = consolidado do projeto | N = so a subfilial N (SubBranch_Id)
SET @SetorId            = '';      -- Sector_Id (GUID) do setor clicado: C11
SET @Status             = NULL;    -- filtro do grid de setores: NULL, 'Processado', 'Aberto', 'Fechado' ou 'NaoContado'
SET @Busca              = NULL;    -- texto de busca (codigo do setor ou inventariante), ou NULL
SET @CustomerId         = 642;     -- Customer_Id: filtro por cliente (C15-S2, C15-S3)
SET @Situacao           = NULL;    -- grid de enderecos: NULL, 'Contado', 'EmAndamento', 'Faltando' ou 'ForaDoArquivo'


-- =====================================================================================================
-- 1a CONTAGEM  |  VISAO GERAL  |  cards e grafico
-- =====================================================================================================

-- [C01] Card "Setores Criados" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    COUNT(*)            AS Setores
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [C02] Card "Setores Abertos" | fonte: BANCO | SELECIONADA
-- Nota do chefe: "nao apresentou resultados". A consulta devolve SEMPRE 1 linha; quando nao ha setor aberto
-- o valor e 0 (conferido no inventario 72930). Se a tela esconde o card quando recebe 0, e regra de exibicao.
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    COUNT(*)            AS Abertos
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Status = 'Aberto';

-- [C03] Card "Setores Contados" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    COUNT(*)            AS Contados
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Status = 'Processado';

-- [C05] Card "Itens por setor" | fonte: BANCO | SELECIONADA
-- Detalhe do card: grid C00 (SKUs por setor).
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    ROUND(AVG(Itens), 0) AS ItensPorSetor
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Status = 'Processado';

-- [C06] Card "Pecas por setor" | fonte: BANCO | SELECIONADA
-- Detalhe do card: grid C00.1 (pecas por setor).
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    ROUND(AVG(PecasContadas), 0) AS PecasPorSetor
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Status = 'Processado';

-- [C07] Grafico "Status dos setores" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    Status,
    COUNT(*)            AS Setores
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
GROUP BY Status;

-- [C08] Card "Pecas contadas" | fonte: BANCO | SELECIONADA
-- Converte CADA setor para 2 casas antes de somar (como na consulta do chefe).
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    SUM(CAST(PecasContadas AS DECIMAL(10,2))) AS PecasContadas
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [C08-S1] * SUGESTAO: total exato + texto ja formatado em pt_BR
-- Ganho: a soma de valores arredondados setor a setor erra por centavos (4820,34 contra o total real 4820,33).
-- Aqui arredonda SO o total. A coluna "Formatado" (texto, ex.: 4.820,33) e para exibir; para calcular use a numerica.
SELECT
    @InventarioProcesso                                    AS Inventory_Id,
    @SubBranch                                             AS SubBranch_Id,
    ROUND(SUM(PecasContadas), 2)                           AS PecasContadas,
    FORMAT(ROUND(SUM(PecasContadas), 2), 2, 'pt_BR')       AS PecasContadasFormatado
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [C04] Card "% Contados" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    ROUND(SUM(Status = 'Processado') / COUNT(*) * 100, 2) AS PercContados
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);


-- =====================================================================================================
-- 1a CONTAGEM  |  GRIDS DE DETALHE (pedido do chefe: um grid para os detalhes dos cards acima)
-- =====================================================================================================

-- [C00] Grid "SKUs contados por setor" | fonte: BANCO | SELECIONADA | detalhe do card C05
-- (5.7: agrupa sobre a view plana vw_inv_setor_leitura)
SELECT
    Inventory_Id,
    SubBranch_Id,
    CodigoSetor              AS Setor,
    COUNT(DISTINCT Codigo)   AS Qtd_Sku
FROM vw_inv_setor_leitura
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
GROUP BY Inventory_Id, SubBranch_Id, CodigoSetor
ORDER BY CodigoSetor, SubBranch_Id;

-- [C00.1] Grid "Pecas contadas por setor" | fonte: BANCO | SELECIONADA | detalhe do card C06
-- (5.7: agrupa sobre a view plana vw_inv_setor_leitura)
SELECT
    Inventory_Id,
    SubBranch_Id,
    CodigoSetor          AS Setor,
    SUM(Quantidade)      AS Qtd_Pecas
FROM vw_inv_setor_leitura
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
GROUP BY Inventory_Id, SubBranch_Id, CodigoSetor
ORDER BY CodigoSetor, SubBranch_Id;

-- [C00-S1] * SUGESTAO: C00 e C00.1 num grid so (SKUs e pecas lado a lado, com o Status do setor)
-- Ganho: 1 consulta no lugar de 2 e leitura direta da view de setores (sem reagrupar as leituras).
-- Mesmo resultado de C00 + C00.1 para os setores Processados (conferido). Setor com leitura mas ainda nao
-- Processado mostra as pecas pelo criterio da view de setores (ver coluna Status), nao a soma bruta das leituras.
SELECT
    Inventory_Id,
    SubBranch_Id,
    CodigoSetor      AS Setor,
    Itens            AS Qtd_Sku,
    PecasContadas    AS Qtd_Pecas,
    Status
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Itens > 0
ORDER BY CodigoSetor, SubBranch_Id;

-- [C11] Grid "Produtos do setor" | fonte: BANCO | SELECIONADA | abre ao clicar num setor (@SetorId)
-- (5.7: soma as leituras do setor sobre a view plana vw_inv_setor_leitura)
SELECT
    Inventory_Id,
    SubBranch_Id,
    Sector_Id,
    CodigoSetor,
    Codigo,
    SUM(Quantidade)  AS PecasContadas
FROM vw_inv_setor_leitura
WHERE Inventory_Id = @InventarioProcesso
  AND Sector_Id    = @SetorId
GROUP BY Inventory_Id, SubBranch_Id, Sector_Id, CodigoSetor, Codigo
ORDER BY PecasContadas DESC, Codigo;


-- =====================================================================================================
-- 1a CONTAGEM  |  TOTAIS, CABECALHO, RESUMO E COMPARATIVO
-- =====================================================================================================

-- [C13] Grid "Setores: soma de pecas (base do % do total contado)" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    COALESCE(SUM(PecasContadas), 0) AS Total
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [C15] Apoio "Cabecalho da tela" | fonte: BANCO | SELECIONADA
SELECT
    Inventory_Id,
    customerid,
    CustomerName,
    CustomerBranchName,
    QtdPecasPrevistas
FROM tbl_inventory
WHERE Inventory_Id = @InventarioProcesso;

-- [C15-S1] * SUGESTAO: cabecalho lido pela view (com Customer_Id, loja e previsto ja em numero)
-- Ganho: nao depende da tabela bruta; QtdPecasPrevistas sai numerica (a tabela guarda texto ' 2.500,00').
SELECT
    Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    Customer_Id,
    CustomerName,
    CustomerBranchName,
    StoreNumber,
    QtdPecasPrevistas
FROM vw_inv_inventario
WHERE Inventory_Id = @InventarioProcesso;

-- [C15-S2] * SUGESTAO: inventarios de um cliente (filtro por Customer_Id na aplicacao)
SELECT
    Inventory_Id,
    NULL               AS SubBranch_Id,
    Customer_Id,
    CustomerBranch_Id,
    CustomerName,
    CustomerBranchName,
    StoreNumber,
    StartDate,
    Encerrado
FROM vw_inv_inventario
WHERE Customer_Id = @CustomerId
ORDER BY StartDate DESC, Inventory_Id DESC;

-- [C15-S3] * SUGESTAO: validacao de acesso (o inventario do QR-Code pertence ao cliente logado?)
-- Devolve 1 linha com Permitido = 1 ou 0; nenhuma linha = inventario inexistente.
SELECT
    Inventory_Id,
    NULL                                          AS SubBranch_Id,
    Customer_Id,
    CASE WHEN Customer_Id = @CustomerId THEN 1 ELSE 0 END AS Permitido
FROM vw_inv_inventario
WHERE Inventory_Id = @InventarioProcesso;

-- [C16] Card "Resumo completo (todos os cards numa linha)" | fonte: BANCO | SELECIONADA
-- @SubBranch NULL le o consolidado (vw_inv_resumo); com valor, le a linha da subfilial (vw_inv_resumo_subfilial).
SELECT
    Inventory_Id,
    NULL AS SubBranch_Id,
    TotalSetores, Abertos, Processados, Fechados, NaoContados, PercContados,
    ItensPorSetor, PecasPorSetor, PecasContadas
FROM vw_inv_resumo
WHERE Inventory_Id = @InventarioProcesso
  AND @SubBranch IS NULL

UNION ALL

SELECT
    Inventory_Id,
    SubBranch_Id,
    TotalSetores, Abertos, Processados, Fechados, NaoContados, PercContados,
    ItensPorSetor, PecasPorSetor, PecasContadas
FROM vw_inv_resumo_subfilial
WHERE Inventory_Id = @InventarioProcesso
  AND SubBranch_Id = @SubBranch;

-- [C16-S1] * SUGESTAO: TODOS os cards da Visao Geral numa unica leitura (substitui C01 a C08 e C16)
-- Ganho: le a view de setores UMA vez (8 consultas viravam 8 leituras) e dispensa o UNION entre duas views.
-- Mesmos valores de C01..C08 (conferido). Inspirada em P1-01. Zero setores nao gera divisao por zero.
SELECT
    @InventarioProcesso                                                  AS Inventory_Id,
    @SubBranch                                                           AS SubBranch_Id,
    COUNT(*)                                                             AS TotalSetores,
    SUM(Status = 'Aberto')                                               AS Abertos,
    SUM(Status = 'Processado')                                           AS Processados,
    SUM(Status = 'Fechado')                                              AS Fechados,
    SUM(Status = 'NaoContado')                                           AS NaoContados,
    ROUND(SUM(Status = 'Processado') / NULLIF(COUNT(*), 0) * 100, 2)     AS PercContados,
    ROUND(AVG(CASE WHEN Status = 'Processado' THEN Itens END), 0)        AS ItensPorSetor,
    ROUND(AVG(CASE WHEN Status = 'Processado' THEN PecasContadas END), 0) AS PecasPorSetor,
    COALESCE(SUM(PecasContadas), 0)                                      AS PecasContadas
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [C23] Grid "Comparativo entre subfiliais (uma linha por subfilial)" | fonte: BANCO | SELECIONADA
-- Lista todas as subfiliais do inventario, tambem as que ainda nao tem setor (aparecem com zeros).
SELECT
    s.Inventory_Id,
    s.SubBranch_Id,
    s.NomeSubBranch,
    COALESCE(r.TotalSetores, 0)  AS TotalSetores,
    COALESCE(r.Processados, 0)   AS Processados,
    COALESCE(r.Abertos, 0)       AS Abertos,
    COALESCE(r.Fechados, 0)      AS Fechados,
    COALESCE(r.NaoContados, 0)   AS NaoContados,
    r.PercContados,
    COALESCE(r.PecasContadas, 0) AS PecasContadas
FROM vw_inv_subfiliais s
LEFT JOIN vw_inv_resumo_subfilial r
       ON  r.Inventory_Id = s.Inventory_Id
       AND r.SubBranch_Id = s.SubBranch_Id
WHERE s.Inventory_Id = @InventarioProcesso
ORDER BY s.CodigoSubBranch, s.SubBranch_Id;


-- [C23-S1] * SUGESTAO: comparativo de subfiliais somando direto da view de setores
-- Ganho: 0,05 s no 8.4 (a selecionada leva ~0,45 s). O filtro do inventario entra na soma, em vez de somar
-- todos os inventarios para depois escolher o seu. Mesmas colunas e mesmos valores (conferido).
SELECT
    s.Inventory_Id,
    s.SubBranch_Id,
    s.NomeSubBranch,
    COALESCE(r.TotalSetores, 0)  AS TotalSetores,
    COALESCE(r.Processados, 0)   AS Processados,
    COALESCE(r.Abertos, 0)       AS Abertos,
    COALESCE(r.Fechados, 0)      AS Fechados,
    COALESCE(r.NaoContados, 0)   AS NaoContados,
    r.PercContados,
    COALESCE(r.PecasContadas, 0) AS PecasContadas
FROM vw_inv_subfiliais s
LEFT JOIN (SELECT SubBranch_Id,
                  COUNT(*)                                              AS TotalSetores,
                  SUM(Status = 'Processado')                            AS Processados,
                  SUM(Status = 'Aberto')                                AS Abertos,
                  SUM(Status = 'Fechado')                               AS Fechados,
                  SUM(Status = 'NaoContado')                            AS NaoContados,
                  ROUND(SUM(Status = 'Processado') / COUNT(*) * 100, 2) AS PercContados,
                  SUM(PecasContadas)                                    AS PecasContadas
             FROM vw_inv_setor_status
            WHERE Inventory_Id = @InventarioProcesso
            GROUP BY SubBranch_Id) r
       ON r.SubBranch_Id = s.SubBranch_Id
WHERE s.Inventory_Id = @InventarioProcesso
ORDER BY s.CodigoSubBranch, s.SubBranch_Id;


-- =====================================================================================================
-- 1a CONTAGEM  |  GRID DE SETORES (com filtro por status e busca)
-- =====================================================================================================

-- [C14] Grid "Setores: uma pagina" | fonte: BANCO | SELECIONADA
-- Pedido do chefe: NomeSubBranch -> SubFilial | CodigoSetor -> Codigo Setor | Contador -> Inventariante |
-- SKU´s, Pecas contadas e Status mantem o nome. Inventory_Id, SubBranch_Id e Sector_Id sao colunas de apoio
-- (o Sector_Id alimenta o clique que abre C11): ocultar no grid.
SELECT
    Inventory_Id,
    SubBranch_Id,
    NomeSubBranch   AS SubFilial,
    Sector_Id,
    CodigoSetor     AS `Codigo Setor`,
    Contador        AS Inventariante,
    Itens           AS `SKU´s`,
    PecasContadas   AS `Peças contadas`,
    Status
FROM vw_inv_setor_status
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND (@Status IS NULL OR Status = @Status)
  AND (@Busca  IS NULL OR CAST(CodigoSetor AS CHAR) LIKE CONCAT('%', @Busca, '%')
                       OR Contador LIKE CONCAT('%', @Busca, '%'))
ORDER BY CodigoSetor, SubBranch_Id
LIMIT 10 OFFSET 0;

-- (C14-S1, que traz total e % por funcao de janela, existe so na versao 8.4)

-- =====================================================================================================
-- 2a CONTAGEM (AUDITORIA / DUPLA CONTAGEM)  |  cards
-- =====================================================================================================

-- [CF01] Card "Setores conferidos" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    (SELECT COUNT(*)
       FROM vw_inv_conferencia_setor
      WHERE Inventory_Id = @InventarioProcesso
        AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)) AS SetoresConferidos,
    COALESCE(SUM(SetoresProcessados), 0)                       AS SetoresProcessados
FROM vw_inv_tipo_conferencia
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [CF02] Card "Acuracidade media" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    ROUND(AVG(PercAcuracidade), 2)                                         AS AcuracidadeMedia,
    ROUND(SUM(PercAcuracidade * TotalItens) / NULLIF(SUM(TotalItens), 0), 2) AS AcuracidadePonderada
FROM vw_inv_conferencia_setor
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [CF03] Card "Itens conferidos" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    COUNT(*)            AS ItensConferidos
FROM vw_inv_conferencia_item
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [CF04] Card "Itens com diferenca" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    SUM(Diferenca <> 0) AS ItensComDiferenca,
    COUNT(*)            AS ItensConferidos
FROM vw_inv_conferencia_item
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);


-- =====================================================================================================
-- 3a CONTAGEM  |  cards
-- =====================================================================================================

-- [CF05] Card "Com 3a contagem" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    SUM(Qtd3 IS NOT NULL AND (Diferenca <> 0 OR Qtd3 <> Qtd1)) AS ComTerceira,
    SUM(OrigemTerceira = 'Coletor')                            AS RecontadosPeloColetor
FROM vw_inv_conferencia_item
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [CF06] Card "Pendentes de 3a" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    SUM(Resultado = 'Pendente') AS PendentesDe3a,
    SUM(TerceiraAmbigua)        AS TerceiraSemSubbranch
FROM vw_inv_conferencia_item
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch);

-- [CF-S1] * SUGESTAO: os cards CF01 a CF06 numa unica leitura
-- Ganho: a view de itens conferidos (a mais pesada da aba) e lida UMA vez, nao quatro. Mesmos valores (conferido).
-- Inspirada em P1-20.
SELECT
    @InventarioProcesso        AS Inventory_Id,
    @SubBranch                 AS SubBranch_Id,
    s.SetoresConferidos,
    t.SetoresProcessados,
    s.AcuracidadeMedia,
    s.AcuracidadePonderada,
    i.ItensConferidos,
    i.ItensComDiferenca,
    i.ComTerceira,
    i.RecontadosPeloColetor,
    i.PendentesDe3a,
    i.TerceiraSemSubbranch
FROM (SELECT COUNT(*)                                                          AS ItensConferidos,
             SUM(Diferenca <> 0)                                               AS ItensComDiferenca,
             SUM(Qtd3 IS NOT NULL AND (Diferenca <> 0 OR Qtd3 <> Qtd1))        AS ComTerceira,
             SUM(OrigemTerceira = 'Coletor')                                   AS RecontadosPeloColetor,
             SUM(Resultado = 'Pendente')                                       AS PendentesDe3a,
             SUM(TerceiraAmbigua)                                              AS TerceiraSemSubbranch
        FROM vw_inv_conferencia_item
       WHERE Inventory_Id = @InventarioProcesso
         AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)) i
CROSS JOIN (SELECT COUNT(*)                                                    AS SetoresConferidos,
                   ROUND(AVG(PercAcuracidade), 2)                              AS AcuracidadeMedia,
                   ROUND(SUM(PercAcuracidade * TotalItens) / NULLIF(SUM(TotalItens), 0), 2) AS AcuracidadePonderada
              FROM vw_inv_conferencia_setor
             WHERE Inventory_Id = @InventarioProcesso
               AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)) s
CROSS JOIN (SELECT COALESCE(SUM(SetoresProcessados), 0)                        AS SetoresProcessados
              FROM vw_inv_tipo_conferencia
             WHERE Inventory_Id = @InventarioProcesso
               AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)) t;


-- =====================================================================================================
-- COMPARACAO ENTRE CONTAGENS, ACERTO POR CONTADOR E SETORES CONFERIDOS
-- =====================================================================================================

-- [CF07] Painel "Comparacao entre contagens" | fonte: BANCO | SELECIONADA
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    Resultado,
    COUNT(*)            AS Itens
FROM vw_inv_conferencia_item
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
GROUP BY Resultado;

-- [CF09] Painel "Acerto por contador" | fonte: BANCO | SELECIONADA
-- *** INFORMACAO MUITO IMPORTANTE (nota do chefe: "nao esquecer de colocar esta informacao") ***
-- O contador acertou quando a contagem dele prevaleceu (Iguais, Ambas ou a propria: Primeira/Segunda).
-- O calculo item a item agora esta na view vw_inv_conferencia_contador; aqui so se agrupa por contador.
SELECT
    @InventarioProcesso                                          AS Inventory_Id,
    @SubBranch                                                   AS SubBranch_Id,
    Contador,
    COUNT(DISTINCT SubBranch_Id, CodigoSetor)                    AS Setores,
    COUNT(*)                                                     AS Itens,
    SUM(Correto)                                                 AS Corretos,
    SUM(Decidido)                                                AS Decididos,
    ROUND(SUM(Correto) / NULLIF(SUM(Decidido), 0) * 100, 2)      AS PercAcerto
FROM vw_inv_conferencia_contador
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
GROUP BY Contador
ORDER BY PercAcerto DESC, Itens DESC, Contador;

-- [CF10] Grid "Setores conferidos" | fonte: BANCO | SELECIONADA
-- A situacao (Pendente / Divergente / Ok) agora vem pronta da view vw_inv_conferencia_setor_situacao.
SELECT
    Inventory_Id,
    SubBranch_Id,
    CodigoSetor,
    Endereco,
    Qtd1,
    Qtd2,
    Diferenca,
    ItensComDiferenca,
    PercAcuracidade,
    Contador1,
    Contador2,
    Contador3,
    Situacao
FROM vw_inv_conferencia_setor_situacao
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
ORDER BY CodigoSetor, SubBranch_Id
LIMIT 15 OFFSET 0;


-- =====================================================================================================
-- ENDERECAMENTO  |  secao sem curadoria do chefe: so SUGESTAO (fonte: MODELO = precisa do arquivo de estoque)
-- =====================================================================================================

-- [EN-S1] * SUGESTAO: cards do Enderecamento numa linha (previstos, contados, em andamento, faltando, %, pecas)
-- Substitui EN01 a EN06 da lista anterior. So considera enderecos previstos no arquivo do cliente.
SELECT
    @InventarioProcesso                                                          AS Inventory_Id,
    @SubBranch                                                                   AS SubBranch_Id,
    COUNT(*)                                                                     AS EnderecosPrevistos,
    COALESCE(SUM(Situacao = 'Contado'), 0)                                       AS Contados,
    COALESCE(SUM(Situacao = 'EmAndamento'), 0)                                   AS EmAndamento,
    COALESCE(SUM(Situacao = 'Faltando'), 0)                                      AS Faltando,
    ROUND(SUM(Situacao = 'Contado') / NULLIF(COUNT(*), 0) * 100, 2)              AS PercEnderecosContados,
    COALESCE(SUM(CASE WHEN Situacao IN ('Faltando', 'EmAndamento') THEN Previsto END), 0) AS PecasPrevistasAContar,
    COALESCE(SUM(CASE WHEN Situacao = 'Contado' THEN Previsto END), 0)           AS PrevistoDosContados,
    COALESCE(SUM(CASE WHEN Situacao = 'Contado' THEN Contado END), 0)            AS ContadoDosContados
FROM vw_inv_endereco_situacao
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND Situacao <> 'ForaDoArquivo';

-- [EN-S2] * SUGESTAO: grid "Enderecos" (filtro por situacao e busca) | Faltando primeiro
SELECT
    Inventory_Id,
    SubBranch_Id,
    Endereco,
    Produtos,
    Previsto,
    Contado,
    Diferenca,
    Setores,
    Contador,
    Situacao
FROM vw_inv_endereco_situacao
WHERE Inventory_Id = @InventarioProcesso
  AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
  AND (@Situacao IS NULL OR Situacao = @Situacao)
  AND (@Busca    IS NULL OR Endereco LIKE CONCAT('%', @Busca, '%')
                         OR Setores  LIKE CONCAT('%', @Busca, '%'))
ORDER BY FIELD(Situacao, 'Faltando', 'EmAndamento', 'ForaDoArquivo', 'Contado'), Endereco
LIMIT 15 OFFSET 0;


-- =====================================================================================================
-- DEPARTAMENTOS  |  fonte: MODELO (le o arquivo de estoque/cadastro do cliente carregado no banco)
-- =====================================================================================================

-- [DP06] Grid "Por departamento (so totais e percentuais)" | fonte: MODELO | SELECIONADA
-- Nota do chefe: "apresenta lentidao". Causa: a view de produtos e lida DUAS vezes (departamentos e totais).
-- A view foi refeita (4,5 s -> 1,4 s por leitura). No MySQL 8.4 existe a DP06-S1, que le uma vez so.
SELECT
    @InventarioProcesso AS Inventory_Id,
    @SubBranch          AS SubBranch_Id,
    d.Departamento,
    d.Produtos,
    d.PecasPrevistas,
    ROUND(d.PecasPrevistas / NULLIF(t.Previstas, 0) * 100, 2)         AS PercDoPrevisto,
    d.PecasContadas,
    ROUND(d.PecasContadas / NULLIF(t.Contadas, 0) * 100, 2)           AS PercDoContado,
    ROUND(d.PecasContadas / NULLIF(d.PecasPrevistas, 0) * 100, 2)     AS PercContado,
    d.Diferenca,
    ROUND(d.ProdutosDivergentes / NULLIF(d.Produtos, 0) * 100, 2)     AS PercProdutosDivergentes,
    d.ProdutosContados,
    d.ProdutosDivergentes,
    d.ValorLiquido,
    d.Acertos,
    d.PecasPrevistasDosContados,
    d.ValorContado,
    d.ValorPrevistoDosContados,
    d.NaoContadosValor
FROM (SELECT Departamento,
             COUNT(*)                                                                   AS Produtos,
             SUM(Contado > 0)                                                           AS ProdutosContados,
             SUM(Diferenca <> 0)                                                        AS ProdutosDivergentes,
             SUM(Teorico)                                                               AS PecasPrevistas,
             SUM(Contado)                                                               AS PecasContadas,
             SUM(Diferenca)                                                             AS Diferenca,
             SUM(Valor)                                                                 AS ValorLiquido,
             SUM(Acertos)                                                               AS Acertos,
             SUM(CASE WHEN Contado > 0 THEN Teorico END)                                AS PecasPrevistasDosContados,
             ROUND(SUM(Contado * Custo), 2)                                             AS ValorContado,
             ROUND(SUM(CASE WHEN Contado > 0 THEN Teorico * Custo END), 2)              AS ValorPrevistoDosContados,
             ROUND(SUM(CASE WHEN Contado = 0 AND Teorico > 0 THEN Teorico * Custo END), 2) AS NaoContadosValor
        FROM vw_inv_divergencia_produto
       WHERE Inventory_Id = @InventarioProcesso
         AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)
       GROUP BY Departamento) d
CROSS JOIN (SELECT SUM(Teorico) AS Previstas,
                   SUM(Contado) AS Contadas
              FROM vw_inv_divergencia_produto
             WHERE Inventory_Id = @InventarioProcesso
               AND (@SubBranch IS NULL OR SubBranch_Id = @SubBranch)) t
ORDER BY d.PecasPrevistas DESC, d.PecasContadas DESC, d.Departamento;

-- (DP06-S1, que le a view de produtos uma vez so por funcao de janela, existe so na versao 8.4)


-- =====================================================================================================
-- APOIO  |  nao estavam na selecao do chefe, mas o seletor "trocar subfilial" precisa delas (SUGESTAO)
-- =====================================================================================================

-- [C22-S1] * SUGESTAO: modo do projeto (separa por subfilial ou consolida por projeto?)
-- ConsolidaPorProjeto = 1: usar @SubBranch = NULL e esconder o seletor. = 0: mostrar "trocar subfilial" (C17-S1).
SELECT
    Inventory_Id,
    NULL                                                        AS SubBranch_Id,
    MAX(ConsolidaPorProjeto)                                    AS ConsolidaPorProjeto,
    CASE WHEN MAX(ConsolidaPorProjeto) = 1 THEN 'Consolidado por projeto'
         ELSE 'Separado por subfilial' END                      AS Modo,
    COUNT(*)                                                    AS Subfiliais,
    MAX(Algoritmo)                                              AS Algoritmo
FROM vw_inv_subfiliais
WHERE Inventory_Id = @InventarioProcesso
GROUP BY Inventory_Id;

-- [C17-S1] * SUGESTAO: lista do controle "trocar subfilial"
SELECT
    Inventory_Id,
    SubBranch_Id,
    CodigoSubBranch,
    NomeSubBranch,
    ConsolidaPorProjeto,
    Algoritmo,
    Setores,
    SetoresProcessados
FROM vw_inv_subfiliais
WHERE Inventory_Id = @InventarioProcesso
ORDER BY CodigoSubBranch, SubBranch_Id;

-- FIM
