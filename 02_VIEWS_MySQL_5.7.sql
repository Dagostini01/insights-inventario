-- =====================================================================================================
-- PAINEL DE ACOMPANHAMENTO - INVENTARIO ONLINE
-- 02_VIEWS_MySQL_5.7.sql  |  VIEWs do banco datasite_inventario  |  Versao revisada (21/11/2026)
--
-- Compatibilidade : MySQL 5.7.7 ou superior (subconsulta no FROM de view so existe a partir do 5.7.7).
--                   Tambem roda no MySQL 8.x, mas para o 8.4 use 01_VIEWS_MySQL_8.4.sql (mais rapido).
-- Como instalar   : mysql -u USUARIO -p --default-character-set=utf8mb4 < 02_VIEWS_MySQL_5.7.sql
--                   (pode rodar de novo quantas vezes quiser: usa CREATE OR REPLACE)
--
-- DIFERENCAS EM RELACAO A VERSAO 8.4 (so estas quatro; todo o resto e identico)
--   1. vw_inv_setor_status : itens e pecas por setor vem de uma subconsulta agrupada (ligada ao setor pela chave),
--      no lugar do LATERAL da versao 8.4 (o LATERAL so existe a partir do 8.0.14).
--      O MySQL 5.7 nao empurra o filtro "Inventory_Id = X" para dentro de view agrupada nem de subconsulta
--      no SELECT; uma subconsulta por setor (leitura por indice) ficaria MAIS LENTA no 5.7.
--   2. vw_inv_setor_leitura : view PLANA (uma linha por leitura) exclusiva do 5.7. As consultas de produtos
--      do setor (C00, C00.1, C11) agrupam em cima dela; no 5.7 a view agrupada vw_inv_setor_produtos le as
--      168 mil leituras a cada consulta, a plana usa o indice do inventario.
--   3. Departamento do produto usa  NOT REGEXP  (a funcao REGEXP_LIKE so existe a partir do 8.0).
--   4. vw_inv_arquivos usa utf8mb4_unicode_ci (ignora acento e maiuscula) no lugar de utf8mb4_unicode_ci
--      (que so existe no 8.x).
--
-- REGRAS DESTE ARQUIVO (valem para todas as views)
--   1. Todo tratamento de texto (conversao de charset, collation, TRIM, normalizacao) fica AQUI, nas views.
--      As consultas ficam simples: so filtram, somam e ordenam.
--   2. Toda coluna de texto sai como utf8mb4 / utf8mb4_general_ci EXPLICITO (inclusive os textos fixos, como
--      Status). Assim a consulta compara texto com qualquer variavel, em qualquer conexao, sem erro 1267
--      (mistura de collations) e sem CONVERT/COLLATE.
--   3. Toda view traz Inventory_Id e SubBranch_Id (excecoes: vw_inv_inventario e vw_inv_resumo, que sao
--      uma linha por inventario, e as views auxiliares da 3a contagem).
--   4. Estado do setor (coluna Status), em ordem de prioridade:
--        Processado  = tbl_sector.Inventoried = 1
--        Fechado     = nao processado e existe transmissao com Status 'Ok'
--        Aberto      = nao processado e so existem tentativas de transmissao sem sucesso
--        NaoContado  = nao processado e nenhuma transmissao registrada
--   5. Desempenho no 5.7: view agrupada (GROUP BY/UNION) e lida inteira antes do filtro. Por isso as views
--      de setor e de produto sao PLANAS ou agrupam o minimo (ver diferencas acima). Cada consulta de cards
--      custa ~0,3 s; prefira as consultas consolidadas (varios cards numa leitura so).
--
-- MUDANCAS EM RELACAO A VERSAO ANTERIOR (resumo; detalhes em LOG_DE_ALTERACOES.md)
--   * vw_inv_setor_status deixou de depender de vw_inv_setor_itens (agrupava 168 mil linhas a cada consulta).
--   * vw_inv_divergencia_produto le o estoque UMA vez (antes lia duas) e resolve departamento so quando falta.
--   * Colunas de texto agora tem collation fixa (antes dependiam da sessao que criou a view).
--   * Novas: vw_inv_inventario (cabecalho + Customer_Id), vw_inv_conferencia_setor_situacao (grid de setores
--     conferidos com a situacao pronta) e vw_inv_conferencia_contador (acerto por contador). Removidas por falta de uso: vw_inv_ean_interno,
--     vw_inv_departamento_interno. vw_inv_setor_itens foi absorvida por vw_inv_setor_status e
--     vw_inv_produto_contado por vw_inv_contado_interno.
--
-- ORDEM DE CRIACAO (uma view so depende das anteriores):
--   01 inventario | 02 subfiliais | 03 arquivos | 04 setor_transmissao | 05 setor_status | 06 resumo
--   07 resumo_subfilial | 08 setor_produtos | 08b setor_leitura (so 5.7) | 09 setor_endereco | 10 conferencia_setor
--   11 terceira_coletor | 12 terceira_contagem_ult | 13 terceira_contagem_cand | 14 terceira_contagem
--   15 conferencia_item | 15b conferencia_setor_situacao | 15c conferencia_contador
--   16 tipo_conferencia | 17 acertos | 19 estoque_produto | 20 contado_interno | 21 acerto_interno
--   22 divergencia_produto | 23 endereco_previsto | 24 endereco_situacao
--   (a antiga 18, vw_inv_produto_contado, foi absorvida pela 20)
-- =====================================================================================================

USE datasite_inventario;

-- Collation de sessao: os textos fixos das views (ex.: 'Processado') nascem com ela.
SET NAMES utf8mb4 COLLATE utf8mb4_general_ci;


-- =====================================================================================================
-- 01  vw_inv_inventario  |  cabecalho do inventario e do cliente (uma linha por inventario)
--     Uso: titulo da tela e filtro por cliente (Customer_Id).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_inventario AS
SELECT
    i.Inventory_Id                                                           AS Inventory_Id,
    i.CustomerId                                                             AS Customer_Id,
    i.CustomerBranchId                                                       AS CustomerBranch_Id,
    i.CustomerName                                                           COLLATE utf8mb4_general_ci AS CustomerName,
    i.CustomerBranchName                                                     COLLATE utf8mb4_general_ci AS CustomerBranchName,
    i.StoreNumber                                                            COLLATE utf8mb4_general_ci AS StoreNumber,
    i.StartDate                                                              AS StartDate,
    CASE WHEN i.Closed = 1 THEN 1 ELSE 0 END                                 AS Encerrado,
    -- Pecas previstas: o cadastro guarda texto (' 39.203,00'). Aqui sai o texto limpo e o numero.
    TRIM(CONVERT(i.QtdPecasPrevistas USING utf8mb4)) COLLATE utf8mb4_general_ci AS QtdPecasPrevistasTexto,
    CASE
        WHEN REPLACE(REPLACE(TRIM(i.QtdPecasPrevistas), '.', ''), ',', '.') REGEXP '^[0-9]+(\\.[0-9]+)?$'
        THEN CAST(REPLACE(REPLACE(TRIM(i.QtdPecasPrevistas), '.', ''), ',', '.') AS DECIMAL(18,3))
    END                                                                      AS QtdPecasPrevistas
FROM tbl_inventory i;


-- =====================================================================================================
-- 02  vw_inv_subfiliais  |  subfiliais do inventario + regra "separa por subfilial ou consolida por projeto"
--     ConsolidaPorProjeto = 1 -> a tela usa @SubBranch = NULL e esconde o seletor "trocar subfilial".
--     Hoje so o algoritmo Regras_Especificas_STMarche consolida. Outro cliente com a mesma regra:
--     acrescente o nome do algoritmo nas duas listas IN (...) abaixo.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_subfiliais AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    sb.SubBranch_Id                                                          AS SubBranch_Id,
    sb.Code                                                                  AS CodigoSubBranch,
    CONVERT(sb.Name USING utf8mb4) COLLATE utf8mb4_general_ci                AS NomeSubBranch,
    CASE
        WHEN le.AlgoritimoEspecifico IN ('Regras_Especificas_STMarche')
          OR lo.AlgoritimoEspecifico IN ('Regras_Especificas_STMarche') THEN 1
        ELSE 0
    END                                                                      AS ConsolidaPorProjeto,
    CONVERT(COALESCE(NULLIF(le.AlgoritimoEspecifico, ''),
                     NULLIF(lo.AlgoritimoEspecifico, '')) USING utf8mb4) COLLATE utf8mb4_general_ci AS Algoritmo,
    (SELECT COUNT(*) FROM tbl_sector s
      WHERE s.SubBranch_Id = sb.SubBranch_Id)                                AS Setores,
    (SELECT COUNT(*) FROM tbl_sector s
      WHERE s.SubBranch_Id = sb.SubBranch_Id AND s.Inventoried = 1)          AS SetoresProcessados
FROM tbl_subbranch sb
LEFT JOIN tbl_file_layout le ON le.FileLayout_Id = sb.LayoutEntry_Id
LEFT JOIN tbl_file_layout lo ON lo.FileLayout_Id = sb.LayoutOutput_Id;


-- =====================================================================================================
-- 03  vw_inv_arquivos  |  arquivos de DataFiles (cadastro e estoque) de cada subfilial
--     O caminho no banco usa '|' no lugar de '\'. A pasta da subfilial e comparada ao nome da subfilial
--     ignorando espaco, '_', '.', '-', acento e maiusculas (collation utf8mb4_unicode_ci).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_arquivos AS
SELECT DISTINCT
    sb.Inventory_Id                                                          AS Inventory_Id,
    sb.SubBranch_Id                                                          AS SubBranch_Id,
    CONVERT(sb.Name USING utf8mb4) COLLATE utf8mb4_general_ci                AS NomeSubBranch,
    CONVERT(f.FileName USING utf8mb4) COLLATE utf8mb4_general_ci             AS Arquivo,
    CONVERT(f.FilePath USING utf8mb4) COLLATE utf8mb4_general_ci             AS CaminhoBanco
FROM tbl_subbranch sb
JOIN tbl_inventory_file_upload f
  ON  f.InventoryId = sb.Inventory_Id
  AND f.FilePath LIKE '%|DataFiles|%'
  -- pasta da subfilial = 4o trecho do caminho; os dois lados sem espaco, '_', '.', '-'
  AND REPLACE(REPLACE(REPLACE(REPLACE(
          CONVERT(SUBSTRING_INDEX(SUBSTRING_INDEX(f.FilePath, '|', 4), '|', -1) USING utf8mb4)
          COLLATE utf8mb4_unicode_ci, ' ', ''), '_', ''), '.', ''), '-', '')
    = REPLACE(REPLACE(REPLACE(REPLACE(
          CONVERT(sb.Name USING utf8mb4)
          COLLATE utf8mb4_unicode_ci, ' ', ''), '_', ''), '.', ''), '-', '')
WHERE f.FileName IN ('estoque_importado.csv', 'product_stock.dat', 'carga_importado.csv', 'product_entry.dat');


-- =====================================================================================================
-- 04  vw_inv_setor_transmissao  |  tentativas de transmissao do coletor, por subfilial + codigo do setor
--     (auxiliar de vw_inv_setor_status; pequena: 23 mil linhas no total)
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_setor_transmissao AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    t.SubBranch_Id                                                           AS SubBranch_Id,
    t.Sector                                                                 AS CodigoSetor,
    COUNT(*)                                                                 AS Tentativas,
    SUM(t.Status = 'Ok')                                                     AS TransmissoesOk,
    MAX(CASE WHEN t.Status = 'Ok' THEN t.QtdPecasRecebidas END)              AS PecasRecebidas,
    MAX(t.DateHour)                                                          AS UltimaTransmissao
FROM tbl_setor_transmitido t
JOIN tbl_subbranch sb ON sb.SubBranch_Id = t.SubBranch_Id
GROUP BY sb.Inventory_Id, t.SubBranch_Id, t.Sector;


-- =====================================================================================================
-- 05  vw_inv_setor_status  |  UMA LINHA POR SETOR (base de quase todos os cards e do grid de setores)
--     Itens   = codigos (SKUs) distintos lidos no setor.
--     PecasContadas = soma das leituras (Processado) ou pecas recebidas na transmissao (Fechado).
--     Itens e pecas sao lidos por indice (LATERAL: uma leitura por setor) so dos setores consultados.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_setor_status AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    sb.SubBranch_Id                                                          AS SubBranch_Id,
    CONVERT(sb.Name USING utf8mb4) COLLATE utf8mb4_general_ci                AS NomeSubBranch,
    s.Sector_Id                                                              AS Sector_Id,
    s.Code                                                                   AS CodigoSetor,
    -- Inventariante: nome gravado pelo coletor; se vazio, o nome do auditor cadastrado
    COALESCE(NULLIF(TRIM(CONVERT(s.NomeAuditorColeta USING utf8mb4)), '') COLLATE utf8mb4_general_ci,
             a.Name COLLATE utf8mb4_general_ci)                              AS Contador,
    COALESCE(i.Itens, 0)                                                     AS Itens,
    CASE
        WHEN s.Inventoried = 1     THEN COALESCE(i.PecasContadas, 0)
        WHEN tr.TransmissoesOk > 0 THEN COALESCE(tr.PecasRecebidas, 0)
        ELSE 0
    END                                                                      AS PecasContadas,
    CASE
        WHEN s.Inventoried = 1     THEN 'Processado'
        WHEN tr.TransmissoesOk > 0 THEN 'Fechado'
        WHEN tr.Tentativas > 0     THEN 'Aberto'
        ELSE 'NaoContado'
    END COLLATE utf8mb4_general_ci                                           AS Status
FROM tbl_sector s
JOIN tbl_subbranch sb          ON sb.SubBranch_Id = s.SubBranch_Id
LEFT JOIN tbl_auditor a        ON a.Auditor_Id    = s.Auditor_Id
LEFT JOIN (SELECT Sector_Id,
                  COUNT(DISTINCT Code) AS Itens,
                  SUM(Quantity)        AS PecasContadas
             FROM tbl_sector_item
            GROUP BY Sector_Id) i ON i.Sector_Id = s.Sector_Id
LEFT JOIN vw_inv_setor_transmissao tr
       ON tr.SubBranch_Id = s.SubBranch_Id
      AND tr.CodigoSetor  = s.Code;


-- =====================================================================================================
-- 06  vw_inv_resumo  |  CARDS e grafico: uma linha por inventario (consolidado)
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_resumo AS
SELECT
    v.Inventory_Id                                                           AS Inventory_Id,
    COUNT(*)                                                                 AS TotalSetores,
    SUM(v.Status = 'Aberto')                                                 AS Abertos,
    SUM(v.Status = 'Processado')                                             AS Processados,
    SUM(v.Status = 'Fechado')                                                AS Fechados,
    SUM(v.Status = 'NaoContado')                                             AS NaoContados,
    ROUND(SUM(v.Status = 'Processado') / COUNT(*) * 100, 2)                  AS PercContados,
    ROUND(AVG(CASE WHEN v.Status = 'Processado' THEN v.Itens END), 0)        AS ItensPorSetor,
    ROUND(AVG(CASE WHEN v.Status = 'Processado' THEN v.PecasContadas END), 0) AS PecasPorSetor,
    SUM(v.PecasContadas)                                                     AS PecasContadas
FROM vw_inv_setor_status v
GROUP BY v.Inventory_Id;


-- =====================================================================================================
-- 07  vw_inv_resumo_subfilial  |  o mesmo resumo, uma linha por Inventory_Id + SubBranch_Id
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_resumo_subfilial AS
SELECT
    v.Inventory_Id                                                           AS Inventory_Id,
    v.SubBranch_Id                                                           AS SubBranch_Id,
    COUNT(*)                                                                 AS TotalSetores,
    SUM(v.Status = 'Aberto')                                                 AS Abertos,
    SUM(v.Status = 'Processado')                                             AS Processados,
    SUM(v.Status = 'Fechado')                                                AS Fechados,
    SUM(v.Status = 'NaoContado')                                             AS NaoContados,
    ROUND(SUM(v.Status = 'Processado') / COUNT(*) * 100, 2)                  AS PercContados,
    ROUND(AVG(CASE WHEN v.Status = 'Processado' THEN v.Itens END), 0)        AS ItensPorSetor,
    ROUND(AVG(CASE WHEN v.Status = 'Processado' THEN v.PecasContadas END), 0) AS PecasPorSetor,
    SUM(v.PecasContadas)                                                     AS PecasContadas
FROM vw_inv_setor_status v
GROUP BY v.Inventory_Id, v.SubBranch_Id;


-- =====================================================================================================
-- 08  vw_inv_setor_produtos  |  produtos lidos em cada setor (detalhe do setor)
--     Sector_Id fica no tipo original (latin1) de proposito: assim o filtro por setor usa o indice.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_setor_produtos AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    si.SubBranch_Id                                                          AS SubBranch_Id,
    si.Sector_Id                                                             AS Sector_Id,
    si.CodeSector                                                            AS CodigoSetor,
    CONVERT(si.Code USING utf8mb4) COLLATE utf8mb4_general_ci                AS Codigo,
    SUM(si.Quantity)                                                         AS PecasContadas,
    COUNT(*)                                                                 AS Leituras
FROM tbl_sector_item si
JOIN tbl_subbranch sb ON sb.SubBranch_Id = si.SubBranch_Id
GROUP BY sb.Inventory_Id, si.SubBranch_Id, si.Sector_Id, si.CodeSector, si.Code;


-- =====================================================================================================
-- 08b vw_inv_setor_leitura  |  EXCLUSIVA DO 5.7: uma linha por leitura do coletor (view plana)
--     As consultas C00, C00.1 e C11 somam e contam em cima desta view. Sector_Id no tipo original (latin1).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_setor_leitura AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    si.SubBranch_Id                                                          AS SubBranch_Id,
    si.Sector_Id                                                             AS Sector_Id,
    si.CodeSector                                                            AS CodigoSetor,
    CONVERT(si.Code USING utf8mb4) COLLATE utf8mb4_general_ci                AS Codigo,
    si.Quantity                                                              AS Quantidade
FROM tbl_sector_item si
JOIN tbl_subbranch sb ON sb.SubBranch_Id = si.SubBranch_Id;


-- =====================================================================================================
-- 09  vw_inv_setor_endereco  |  setores que tem enderecamento (rua/prateleira) preenchido
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_setor_endereco AS
SELECT
    v.Inventory_Id                                                           AS Inventory_Id,
    v.SubBranch_Id                                                           AS SubBranch_Id,
    v.NomeSubBranch                                                          AS NomeSubBranch,
    v.Sector_Id                                                              AS Sector_Id,
    v.CodigoSetor                                                            AS CodigoSetor,
    TRIM(CONVERT(s.Enderecamento USING utf8mb4)) COLLATE utf8mb4_general_ci  AS Endereco,
    v.Contador                                                               AS Contador,
    v.Itens                                                                  AS Itens,
    v.PecasContadas                                                          AS PecasContadas,
    v.Status                                                                 AS Status
FROM vw_inv_setor_status v
JOIN tbl_sector s ON s.Sector_Id = v.Sector_Id
WHERE COALESCE(TRIM(s.Enderecamento), '') <> '';


-- =====================================================================================================
-- 10  vw_inv_conferencia_setor  |  Auditoria / dupla contagem: um registro por setor conferido
--     Qtd1 = 1a contagem (Datasite) | Qtd2 = 2a contagem (cliente/auditoria)
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_conferencia_setor AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    a.SubBranch_Id                                                           AS SubBranch_Id,
    CONVERT(sb.Name USING utf8mb4) COLLATE utf8mb4_general_ci                AS NomeSubBranch,
    a.CodSetor                                                               AS CodigoSetor,
    TRIM(CONVERT(s.Enderecamento USING utf8mb4)) COLLATE utf8mb4_general_ci  AS Endereco,
    a.QtdDataSite                                                            AS Qtd1,
    a.QtdCliente                                                             AS Qtd2,
    a.Diferenca                                                              AS Diferenca,
    a.QtdCorreta                                                             AS QtdCorreta,
    a.AnaliseCorreta                                                         AS AnaliseCorreta,
    CASE WHEN a.Analisado = 1 THEN 1 ELSE 0 END                             AS Analisado,
    a.HoraAnalise                                                            AS HoraAnalise,
    NULLIF(TRIM(CONVERT(a.NomeRecontador1 USING utf8mb4)), '') COLLATE utf8mb4_general_ci AS Contador1,
    NULLIF(TRIM(CONVERT(a.NomeRecontador2 USING utf8mb4)), '') COLLATE utf8mb4_general_ci AS Contador2,
    NULLIF(TRIM(CONVERT(a.NomeRecontador3 USING utf8mb4)), '') COLLATE utf8mb4_general_ci AS Contador3,
    COALESCE(a.ItensComDiferencas, 0)                                        AS ItensComDiferenca,
    COALESCE(a.TotalItens, 0)                                                AS TotalItens,
    a.PercAcuracidade                                                        AS PercAcuracidade,
    CONVERT(a.Observacoes USING utf8mb4) COLLATE utf8mb4_general_ci          AS Observacoes
FROM tbl_setor_acuracidade a
JOIN tbl_subbranch sb  ON sb.SubBranch_Id = a.SubBranch_Id
LEFT JOIN tbl_sector s ON s.SubBranch_Id  = a.SubBranch_Id
                      AND s.Code          = a.CodSetor;


-- =====================================================================================================
-- 11  vw_inv_terceira_coletor  |  3a contagem feita no coletor (tbl_item_setor_cliente, Acerto = 1)
--     Responsavel = nome do 3o recontador gravado no setor.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_terceira_coletor AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    c.SubBranch_Id                                                           AS SubBranch_Id,
    c.CodSetor                                                               AS CodigoSetor,
    c.Codigo                                                                 AS Codigo,
    SUM(c.Quantidade)                                                        AS Qtd3,
    MAX(CONVERT(r.Recontador3 USING utf8mb4) COLLATE utf8mb4_general_ci)     AS Responsavel
FROM tbl_item_setor_cliente c
JOIN tbl_subbranch sb ON sb.SubBranch_Id = c.SubBranch_Id
LEFT JOIN (SELECT a.SubBranch_Id, a.CodSetor, MAX(NULLIF(a.NomeRecontador3, '')) AS Recontador3
             FROM tbl_setor_acuracidade a
            GROUP BY a.SubBranch_Id, a.CodSetor) r
       ON r.SubBranch_Id = c.SubBranch_Id
      AND r.CodSetor     = c.CodSetor
WHERE c.Acerto = 1
GROUP BY sb.Inventory_Id, c.SubBranch_Id, c.CodSetor, c.Codigo;


-- =====================================================================================================
-- 12  vw_inv_terceira_contagem_ult  |  ultimo acerto de recontagem lancado pela retaguarda (por setor e codigo)
--     tbl_acerto_recontagem nao tem SubBranch_Id: por isso esta view nao traz essa coluna.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_terceira_contagem_ult AS
SELECT
    r.Inventory_Id                                                           AS Inventory_Id,
    r.CodeSector                                                             AS CodigoSetor,
    r.Code                                                                   AS Codigo,
    MAX(r.QtdeAcertada)                                                      AS Qtd3,
    MAX(r.QtdeAnterior)                                                      AS QtdAnterior,
    MAX(r.ContagemCorretaAcerto)                                             AS ContagemCorreta,
    MAX(r.Responsavel)                                                       AS Responsavel,
    MAX(r.DataHoraAcerto)                                                    AS DataHora
FROM tbl_acerto_recontagem r
JOIN (SELECT Inventory_Id, CodeSector, Code, MAX(DataHoraAcerto) AS Ult
        FROM tbl_acerto_recontagem
       GROUP BY Inventory_Id, CodeSector, Code) u
  ON  u.Inventory_Id = r.Inventory_Id
  AND u.CodeSector   = r.CodeSector
  AND u.Code         = r.Code
  AND u.Ult         <=> r.DataHoraAcerto
GROUP BY r.Inventory_Id, r.CodeSector, r.Code;


-- =====================================================================================================
-- 13  vw_inv_terceira_contagem_cand  |  candidatas a 3a contagem ligadas ao item da dupla contagem
--     Bate = 1 quando a quantidade anterior da recontagem coincide com a 1a ou a 2a contagem.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_terceira_contagem_cand AS
SELECT
    t.Inventory_Id                                                           AS Inventory_Id,
    i.SubBranch_Id                                                           AS SubBranch_Id,
    t.CodigoSetor                                                            AS CodigoSetor,
    t.Codigo                                                                 AS Codigo,
    t.Qtd3                                                                   AS Qtd3,
    t.QtdAnterior                                                            AS QtdAnterior,
    t.ContagemCorreta                                                        AS ContagemCorreta,
    t.Responsavel                                                            AS Responsavel,
    t.DataHora                                                               AS DataHora,
    CASE WHEN t.QtdAnterior = i.QuantDataSite
           OR t.QtdAnterior = i.QuantCliente THEN 1 ELSE 0 END               AS Bate
FROM vw_inv_terceira_contagem_ult t
JOIN tbl_subbranch sb                  ON sb.Inventory_Id = t.Inventory_Id
JOIN tbl_item_setor_acuracidade i      ON i.SubBranch_Id  = sb.SubBranch_Id
                                      AND i.CodSetor      = t.CodigoSetor
                                      AND COALESCE(NULLIF(i.CodDataSite, ''), i.CodCliente) = t.Codigo;


-- =====================================================================================================
-- 14  vw_inv_terceira_contagem  |  3a contagem da retaguarda ja atribuida a uma subfilial
--     Atribuicao: Unica (1 candidata) | Desempate (varias, esta bate) | Descartada | Ambigua
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_terceira_contagem AS
SELECT
    c.Inventory_Id                                                           AS Inventory_Id,
    c.SubBranch_Id                                                           AS SubBranch_Id,
    c.CodigoSetor                                                            AS CodigoSetor,
    c.Codigo                                                                 AS Codigo,
    c.Qtd3                                                                   AS Qtd3,
    c.QtdAnterior                                                            AS QtdAnterior,
    c.ContagemCorreta                                                        AS ContagemCorreta,
    c.Responsavel                                                            AS Responsavel,
    c.DataHora                                                               AS DataHora,
    CASE
        WHEN n.Candidatas = 1                 THEN 'Unica'
        WHEN n.ComBate = 1 AND c.Bate = 1     THEN 'Desempate'
        WHEN n.ComBate = 1                    THEN 'Descartada'
        ELSE 'Ambigua'
    END COLLATE utf8mb4_general_ci                                           AS Atribuicao
FROM vw_inv_terceira_contagem_cand c
JOIN (SELECT Inventory_Id, CodigoSetor, Codigo, COUNT(*) AS Candidatas, SUM(Bate) AS ComBate
        FROM vw_inv_terceira_contagem_cand
       GROUP BY Inventory_Id, CodigoSetor, Codigo) n
  ON  n.Inventory_Id = c.Inventory_Id
  AND n.CodigoSetor  = c.CodigoSetor
  AND n.Codigo       = c.Codigo;


-- =====================================================================================================
-- 15  vw_inv_conferencia_item  |  Auditoria / dupla contagem: um registro por item conferido
--     Qtd1 = 1a contagem | Qtd2 = 2a | Qtd3 = 3a (coletor ou retaguarda)
--     ValorFinal: 3a contagem > quantidade correta da analise (Ajustado = 1) > 1a = 2a > sem valor (Pendente)
--     Resultado : Iguais | Pendente | Ambas | Primeira | Segunda | Nenhuma
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_conferencia_item AS
SELECT
    x.Inventory_Id                                                           AS Inventory_Id,
    x.SubBranch_Id                                                           AS SubBranch_Id,
    x.CodigoSetor                                                            AS CodigoSetor,
    CONVERT(x.Codigo USING utf8mb4) COLLATE utf8mb4_general_ci               AS Codigo,
    x.Qtd1                                                                   AS Qtd1,
    x.Qtd2                                                                   AS Qtd2,
    x.Diferenca                                                              AS Diferenca,
    x.Qtd3                                                                   AS Qtd3,
    x.ResponsavelTerceira                                                    AS ResponsavelTerceira,
    x.OrigemTerceira COLLATE utf8mb4_general_ci                              AS OrigemTerceira,
    x.ValorFinal                                                             AS ValorFinal,
    x.Ajustado                                                               AS Ajustado,
    x.TerceiraAmbigua                                                        AS TerceiraAmbigua,
    CASE
        WHEN x.Diferenca = 0 AND x.ValorFinal = x.Qtd1             THEN 'Iguais'
        WHEN x.ValorFinal IS NULL                                  THEN 'Pendente'
        WHEN x.ValorFinal = x.Qtd1 AND x.ValorFinal = x.Qtd2       THEN 'Ambas'
        WHEN x.ValorFinal = x.Qtd1                                 THEN 'Primeira'
        WHEN x.ValorFinal = x.Qtd2                                 THEN 'Segunda'
        ELSE 'Nenhuma'
    END COLLATE utf8mb4_general_ci                                           AS Resultado
FROM (
    SELECT
        sb.Inventory_Id,
        i.SubBranch_Id,
        i.CodSetor                                                           AS CodigoSetor,
        COALESCE(NULLIF(i.CodDataSite, ''), i.CodCliente)                    AS Codigo,
        i.QuantDataSite                                                      AS Qtd1,
        i.QuantCliente                                                       AS Qtd2,
        ABS(i.QuantDataSite - i.QuantCliente)                                AS Diferenca,
        CASE WHEN k.Qtd3 IS NOT NULL THEN k.Qtd3
             WHEN t.Atribuicao IN ('Unica', 'Desempate') THEN t.Qtd3 END     AS Qtd3,
        CASE WHEN k.Qtd3 IS NOT NULL THEN k.Responsavel
             WHEN t.Atribuicao IN ('Unica', 'Desempate')
             THEN CONVERT(t.Responsavel USING utf8mb4) COLLATE utf8mb4_general_ci END AS ResponsavelTerceira,
        CASE WHEN k.Qtd3 IS NOT NULL THEN 'Coletor'
             WHEN t.Atribuicao IN ('Unica', 'Desempate') THEN 'Retaguarda' END AS OrigemTerceira,
        CASE WHEN k.Qtd3 IS NOT NULL THEN k.Qtd3
             WHEN t.Atribuicao IN ('Unica', 'Desempate') THEN t.Qtd3
             WHEN i.Ajustado = 1 AND i.QtdCorreta IS NOT NULL THEN i.QtdCorreta
             WHEN i.QuantDataSite = i.QuantCliente THEN i.QuantDataSite END  AS ValorFinal,
        CASE WHEN i.Ajustado = 1 THEN 1 ELSE 0 END                           AS Ajustado,
        CASE WHEN k.Qtd3 IS NULL AND t.Atribuicao = 'Ambigua' THEN 1 ELSE 0 END AS TerceiraAmbigua
    FROM tbl_item_setor_acuracidade i
    JOIN tbl_subbranch sb ON sb.SubBranch_Id = i.SubBranch_Id
    LEFT JOIN vw_inv_terceira_coletor k
           ON  k.SubBranch_Id = i.SubBranch_Id
           AND k.CodigoSetor  = i.CodSetor
           AND k.Codigo       = COALESCE(NULLIF(i.CodDataSite, ''), i.CodCliente)
    LEFT JOIN vw_inv_terceira_contagem t
           ON  t.Inventory_Id = sb.Inventory_Id
           AND t.SubBranch_Id = i.SubBranch_Id
           AND t.CodigoSetor  = i.CodSetor
           AND t.Codigo       = COALESCE(NULLIF(i.CodDataSite, ''), i.CodCliente)
) x;


-- =====================================================================================================
-- 15b vw_inv_conferencia_setor_situacao  |  grid "Setores conferidos": conferencia por setor + situacao
--     ItensPendentes = itens do setor sem valor final (Resultado = 'Pendente')
--     Situacao: Pendente (algum item sem valor final) | Divergente (ha diferenca entre 1a e 2a) | Ok
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_conferencia_setor_situacao AS
SELECT
    s.Inventory_Id                                                           AS Inventory_Id,
    s.SubBranch_Id                                                           AS SubBranch_Id,
    s.NomeSubBranch                                                          AS NomeSubBranch,
    s.CodigoSetor                                                            AS CodigoSetor,
    s.Endereco                                                               AS Endereco,
    s.Qtd1                                                                   AS Qtd1,
    s.Qtd2                                                                   AS Qtd2,
    s.Diferenca                                                              AS Diferenca,
    s.ItensComDiferenca                                                      AS ItensComDiferenca,
    s.PercAcuracidade                                                        AS PercAcuracidade,
    s.Contador1                                                              AS Contador1,
    s.Contador2                                                              AS Contador2,
    s.Contador3                                                              AS Contador3,
    COALESCE(p.Pendentes, 0)                                                 AS ItensPendentes,
    CASE
        WHEN COALESCE(p.Pendentes, 0) > 0                                    THEN 'Pendente'
        WHEN COALESCE(s.ItensComDiferenca, 0) > 0
          OR ABS(COALESCE(s.Diferenca, 0)) > 0                               THEN 'Divergente'
        ELSE 'Ok'
    END COLLATE utf8mb4_general_ci                                           AS Situacao
FROM vw_inv_conferencia_setor s
LEFT JOIN (SELECT Inventory_Id, SubBranch_Id, CodigoSetor, SUM(Resultado = 'Pendente') AS Pendentes
             FROM vw_inv_conferencia_item
            GROUP BY Inventory_Id, SubBranch_Id, CodigoSetor) p
       ON  p.Inventory_Id = s.Inventory_Id
       AND p.SubBranch_Id = s.SubBranch_Id
       AND p.CodigoSetor  = s.CodigoSetor;


-- =====================================================================================================
-- 15c vw_inv_conferencia_contador  |  acerto por contador: uma linha por item conferido de cada contador
--     O item conta para o 1o contador (Contador1) e para o 2o (Contador2) do setor.
--     Correto = a contagem do contador foi a que prevaleceu | Decidido = item ja tem resultado (nao Pendente)
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_conferencia_contador AS
SELECT
    i.Inventory_Id                                                           AS Inventory_Id,
    i.SubBranch_Id                                                           AS SubBranch_Id,
    i.CodigoSetor                                                            AS CodigoSetor,
    s.Contador1                                                              AS Contador,
    CASE WHEN i.Resultado IN ('Iguais', 'Ambas', 'Primeira') THEN 1 ELSE 0 END AS Correto,
    CASE WHEN i.Resultado <> 'Pendente' THEN 1 ELSE 0 END                    AS Decidido
FROM vw_inv_conferencia_item i
JOIN vw_inv_conferencia_setor s
  ON  s.Inventory_Id = i.Inventory_Id
  AND s.SubBranch_Id = i.SubBranch_Id
  AND s.CodigoSetor  = i.CodigoSetor
WHERE s.Contador1 IS NOT NULL

UNION ALL

SELECT
    i.Inventory_Id,
    i.SubBranch_Id,
    i.CodigoSetor,
    s.Contador2,
    CASE WHEN i.Resultado IN ('Iguais', 'Ambas', 'Segunda') THEN 1 ELSE 0 END,
    CASE WHEN i.Resultado <> 'Pendente' THEN 1 ELSE 0 END
FROM vw_inv_conferencia_item i
JOIN vw_inv_conferencia_setor s
  ON  s.Inventory_Id = i.Inventory_Id
  AND s.SubBranch_Id = i.SubBranch_Id
  AND s.CodigoSetor  = i.CodigoSetor
WHERE s.Contador2 IS NOT NULL;


-- =====================================================================================================
-- 16  vw_inv_tipo_conferencia  |  tipo de conferencia por subfilial (etiqueta do painel)
--     DuplaContagem: ha endereco nos setores OU todos os setores processados foram conferidos
--     Auditoria    : conferencia parcial | SemConferencia: nenhum setor conferido
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_tipo_conferencia AS
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    sb.SubBranch_Id                                                          AS SubBranch_Id,
    CONVERT(sb.Name USING utf8mb4) COLLATE utf8mb4_general_ci                AS NomeSubBranch,
    COALESCE(st.Processados, 0)                                              AS SetoresProcessados,
    COALESCE(st.ComEndereco, 0)                                              AS SetoresComEndereco,
    COALESCE(ac.SetoresConferidos, 0)                                        AS SetoresConferidos,
    CASE
        WHEN COALESCE(ac.SetoresConferidos, 0) = 0                           THEN 'SemConferencia'
        WHEN COALESCE(st.ComEndereco, 0) > 0
          OR ac.SetoresConferidos >= COALESCE(st.Processados, 0)             THEN 'DuplaContagem'
        ELSE 'Auditoria'
    END COLLATE utf8mb4_general_ci                                           AS TipoConferencia
FROM tbl_subbranch sb
LEFT JOIN (SELECT SubBranch_Id,
                  SUM(Inventoried = 1)                            AS Processados,
                  SUM(COALESCE(TRIM(Enderecamento), '') <> '')    AS ComEndereco
             FROM tbl_sector
            GROUP BY SubBranch_Id) st ON st.SubBranch_Id = sb.SubBranch_Id
LEFT JOIN (SELECT SubBranch_Id, COUNT(DISTINCT CodSetor) AS SetoresConferidos
             FROM tbl_setor_acuracidade
            GROUP BY SubBranch_Id) ac ON ac.SubBranch_Id = sb.SubBranch_Id;


-- =====================================================================================================
-- 17  vw_inv_acertos  |  acertos lancados (antes e depois), da retaguarda e do mobile
--     TipoCodigo: 1 = inclusao | 2 = exclusao | 3 = alteracao
--     Mobile entra so quando NAO existe o mesmo acerto na retaguarda (evita contar duas vezes).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_acertos AS
-- Acertos da retaguarda
SELECT
    sb.Inventory_Id                                                          AS Inventory_Id,
    cd.SubBranchId                                                           AS SubBranch_Id,
    cd.CodeSector                                                            AS CodigoSetor,
    CONVERT(cd.Code USING utf8mb4) COLLATE utf8mb4_general_ci                AS Codigo,
    CONVERT(cd.Address USING utf8mb4) COLLATE utf8mb4_general_ci             AS Endereco,
    cd.PreviousQuantity                                                      AS QtdAnterior,
    cd.NewQuantity                                                           AS QtdNova,
    cd.NewQuantity - cd.PreviousQuantity                                     AS Ajuste,
    cd.CorrectionType                                                        AS TipoCodigo,
    cd.ReasonCorrection                                                      AS MotivoCodigo,
    cd.WhoAudited                                                            AS QuemAuditouCodigo,
    cd.DateTime                                                              AS DataHora,
    'Retaguarda' COLLATE utf8mb4_general_ci                                  AS Origem,
    1                                                                        AS Aprovado,
    CAST(NULL AS CHAR(100) CHARACTER SET utf8mb4) COLLATE utf8mb4_general_ci AS Responsavel
FROM tbl_correct_divergency cd
JOIN tbl_subbranch sb ON sb.SubBranch_Id = cd.SubBranchId

UNION ALL

-- Acertos feitos pelo mobile (ainda sem lancamento equivalente na retaguarda)
SELECT
    m.Inventory_Id,
    m.SubBranch_Id,
    m.CodigoSetor,
    m.Codigo,
    CAST(NULL AS CHAR(50) CHARACTER SET utf8mb4) COLLATE utf8mb4_general_ci  AS Endereco,
    m.QtdAnterior,
    m.QtdNova,
    m.QtdNova - m.QtdAnterior                                                AS Ajuste,
    m.TipoCodigo,
    NULL                                                                     AS MotivoCodigo,
    NULL                                                                     AS QuemAuditouCodigo,
    m.DataHora,
    'Mobile' COLLATE utf8mb4_general_ci                                      AS Origem,
    m.Aprovado,
    m.Responsavel
FROM (
    SELECT
        sb.Inventory_Id,
        mb.SubBranchId                                                       AS SubBranch_Id,
        mb.CodeSector                                                        AS CodigoSetor,
        CONVERT(mb.Code USING utf8mb4) COLLATE utf8mb4_general_ci            AS Codigo,
        -- quantidade antes: ultima alteracao registrada; sem historico e pendente, usa a leitura atual
        COALESCE((SELECT h.Quantity_old
                    FROM tbl_historico_alteracao h
                   WHERE h.SectorItem_Id = mb.SectorItem_Id
                   ORDER BY h.DateHour DESC LIMIT 1),
                 CASE WHEN mb.AcertoAprovado = 0 THEN si.Quantity END)       AS QtdAnterior,
        mb.NovaQtd                                                           AS QtdNova,
        mb.CorrectionType                                                    AS TipoCodigo,
        COALESCE(mb.DataHoraAprovacao, mb.DataHoraCriacao)                   AS DataHora,
        CASE WHEN mb.AcertoAprovado = 1 THEN 1 ELSE 0 END                    AS Aprovado,
        CONVERT(COALESCE(mb.UsuarioAprovacao, mb.UsuarioProcessamento) USING utf8mb4)
            COLLATE utf8mb4_general_ci                                       AS Responsavel
    FROM tbl_correcoes_por_mobile mb
    JOIN tbl_subbranch sb         ON sb.SubBranch_Id  = mb.SubBranchId
    LEFT JOIN tbl_sector_item si  ON si.SectorItem_Id = mb.SectorItem_Id
    WHERE NOT EXISTS (SELECT 1
                        FROM tbl_correct_divergency cd
                       WHERE cd.SubBranchId = mb.SubBranchId
                         AND cd.CodeSector  = mb.CodeSector
                         AND cd.Code        = mb.Code)
) m;


-- =====================================================================================================
-- 19  vw_inv_estoque_produto  |  estoque previsto (arquivo do cliente) por produto
--     Teorico = soma, por endereco, da maior quantidade informada (o arquivo pode repetir a linha).
--     Departamento/Descricao: stg_estoque_cliente; Custo: maior custo informado.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_estoque_produto AS
SELECT
    p.Inventory_Id                                                           AS Inventory_Id,
    p.SubBranch_Id                                                           AS SubBranch_Id,
    p.CodigoInterno                                                          AS Interno,
    SUM(p.Qtde)                                                              AS Teorico,
    MAX(p.Custo)                                                             AS Custo,
    MAX(p.Departamento)                                                      AS Departamento,
    MAX(p.Descricao)                                                         AS Descricao
FROM (
    -- 1o nivel: uma linha por produto + endereco (junta com a subfilial aqui para o filtro por inventario)
    SELECT
        sb.Inventory_Id                         AS Inventory_Id,
        e.SubBranch_Id                          AS SubBranch_Id,
        e.CodigoInterno                         AS CodigoInterno,
        e.Endereco                              AS Endereco,
        MAX(e.Qtde)                             AS Qtde,
        MAX(e.Custo)                            AS Custo,
        MAX(NULLIF(e.Departamento, ''))         AS Departamento,
        MAX(e.Descricao)                        AS Descricao
    FROM stg_estoque_cliente e
    JOIN tbl_subbranch sb ON sb.SubBranch_Id = e.SubBranch_Id
    GROUP BY sb.Inventory_Id, e.SubBranch_Id, e.CodigoInterno, e.Endereco
) p
GROUP BY p.Inventory_Id, p.SubBranch_Id, p.CodigoInterno;


-- =====================================================================================================
-- 20  vw_inv_contado_interno  |  pecas contadas por CODIGO INTERNO do cliente
--     O coletor le EAN ou codigo interno. O EAN e traduzido para o interno pelo estoque; se nao achar,
--     pelo cadastro (carga); se nao achar, o proprio codigo lido vale como interno.
--     Considera so subfiliais com estoque carregado (stg_estoque_cliente): so nelas existe codigo interno.
--     Isso evita ler as 168 mil leituras de todos os inventarios a cada consulta.
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_contado_interno AS
SELECT
    x.Inventory_Id                                                           AS Inventory_Id,
    x.SubBranch_Id                                                           AS SubBranch_Id,
    x.Interno                                                                AS Interno,
    SUM(x.PecasContadas)                                                     AS Contado
FROM (
    SELECT
        c.Inventory_Id,
        c.SubBranch_Id,
        c.PecasContadas,
        COALESCE(
            CASE WHEN c.Codigo <> '' THEN
                COALESCE(
                    (SELECT MIN(e.CodigoInterno) FROM stg_estoque_cliente e
                      WHERE e.SubBranch_Id = c.SubBranch_Id AND e.EAN = c.Codigo),
                    (SELECT MIN(g.CodigoInterno) FROM stg_carga_cliente g
                      WHERE g.SubBranch_Id = c.SubBranch_Id AND g.EAN = c.Codigo))
            END,
            c.Codigo)                                                        AS Interno
    FROM (
        -- pecas por codigo lido, em cada subfilial com estoque carregado
        SELECT
            sb.Inventory_Id                                                  AS Inventory_Id,
            si.SubBranch_Id                                                  AS SubBranch_Id,
            CONVERT(si.Code USING utf8mb4) COLLATE utf8mb4_general_ci        AS Codigo,
            SUM(si.Quantity)                                                 AS PecasContadas
        FROM tbl_sector_item si
        JOIN tbl_subbranch sb ON sb.SubBranch_Id = si.SubBranch_Id
        WHERE EXISTS (SELECT 1 FROM stg_estoque_cliente x WHERE x.SubBranch_Id = si.SubBranch_Id)
        GROUP BY sb.Inventory_Id, si.SubBranch_Id, si.Code
    ) c
) x
GROUP BY x.Inventory_Id, x.SubBranch_Id, x.Interno;


-- =====================================================================================================
-- 21  vw_inv_acerto_interno  |  acertos por CODIGO INTERNO (mesma traducao de EAN da view anterior)
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_acerto_interno AS
SELECT
    x.Inventory_Id                                                           AS Inventory_Id,
    x.SubBranch_Id                                                           AS SubBranch_Id,
    x.Interno                                                                AS Interno,
    COUNT(*)                                                                 AS Acertos,
    COALESCE(SUM(x.Ajuste), 0)                                               AS Ajuste,
    COALESCE(SUM(x.Aprovado = 0), 0)                                         AS AcertosPendentes
FROM (
    SELECT
        a.Inventory_Id,
        a.SubBranch_Id,
        a.Ajuste,
        a.Aprovado,
        COALESCE(
            CASE WHEN a.Codigo <> '' THEN
                COALESCE(
                    (SELECT MIN(e.CodigoInterno) FROM stg_estoque_cliente e
                      WHERE e.SubBranch_Id = a.SubBranch_Id AND e.EAN = a.Codigo),
                    (SELECT MIN(g.CodigoInterno) FROM stg_carga_cliente g
                      WHERE g.SubBranch_Id = a.SubBranch_Id AND g.EAN = a.Codigo))
            END,
            a.Codigo)                                                        AS Interno
    FROM vw_inv_acertos a
) x
GROUP BY x.Inventory_Id, x.SubBranch_Id, x.Interno;


-- =====================================================================================================
-- 22  vw_inv_divergencia_produto  |  UM REGISTRO POR PRODUTO: previsto x contado
--     Teorico = previsto no estoque | Contado = contado (ja com acertos) | Diferenca = Contado - Teorico
--     Valor = Diferenca x Custo | Cadastrado = 1 se o produto existe no estoque ou no cadastro do cliente
--     Entram so subfiliais com estoque carregado em stg_estoque_cliente.
--     O estoque e lido UMA vez: Parte 1 = produtos do estoque; Parte 2 = produtos contados/acertados
--     que NAO estao no estoque (ex.: produto fora do arquivo).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_divergencia_produto AS
SELECT
    d.Inventory_Id                                                           AS Inventory_Id,
    d.SubBranch_Id                                                           AS SubBranch_Id,
    d.Interno                                                                AS Interno,
    d.Departamento                                                           AS Departamento,
    d.Descricao                                                              AS Descricao,
    d.Teorico                                                                AS Teorico,
    d.Contado                                                                AS Contado,
    d.Diferenca                                                              AS Diferenca,
    d.Custo                                                                  AS Custo,
    d.Acertos                                                                AS Acertos,
    d.Ajuste                                                                 AS Ajuste,
    d.AcertosPendentes                                                       AS AcertosPendentes,
    d.Cadastrado                                                             AS Cadastrado,
    ROUND(d.Diferenca * d.Custo, 2)                                          AS Valor
FROM (
    SELECT
        u.Inventory_Id,
        u.SubBranch_Id,
        u.Interno,
        -- Departamento: o do estoque; se faltar, o do cadastro (ignora departamento so numerico)
        COALESCE(NULLIF(COALESCE(u.Departamento,
                                 (SELECT MAX(g.Departamento)
                                    FROM stg_carga_cliente g
                                   WHERE g.SubBranch_Id   = u.SubBranch_Id
                                     AND g.CodigoInterno  = u.Interno
                                     AND g.Departamento  <> ''
                                     AND g.Departamento NOT REGEXP '^[0-9]+$'), ''),
                 ''), '(sem departamento)') COLLATE utf8mb4_general_ci       AS Departamento,
        u.Descricao,
        u.Teorico,
        COALESCE(c.Contado, 0)                                               AS Contado,
        -- diferencas menores que 0,0005 peca sao tratadas como zero
        CASE WHEN ABS(COALESCE(c.Contado, 0) - u.Teorico) < 0.0005 THEN 0
             ELSE ROUND(COALESCE(c.Contado, 0) - u.Teorico, 6) END           AS Diferenca,
        u.Custo,
        COALESCE(a.Acertos, 0)                                               AS Acertos,
        COALESCE(a.Ajuste, 0)                                                AS Ajuste,
        COALESCE(a.AcertosPendentes, 0)                                      AS AcertosPendentes,
        CASE WHEN u.NoEstoque = 1
               OR EXISTS (SELECT 1 FROM stg_carga_cliente g
                           WHERE g.SubBranch_Id  = u.SubBranch_Id
                             AND g.CodigoInterno = u.Interno) THEN 1
             ELSE 0 END                                                      AS Cadastrado
    FROM (
        -- Parte 1: produtos do estoque do cliente (o estoque e lido uma unica vez)
        SELECT Inventory_Id, SubBranch_Id, Interno, Departamento, Descricao, Teorico, Custo, 1 AS NoEstoque
        FROM vw_inv_estoque_produto

        UNION ALL

        -- Parte 2: produtos contados ou acertados que NAO estao no estoque (so subfiliais com estoque carregado)
        SELECT k.Inventory_Id, k.SubBranch_Id, k.Interno, NULL, NULL, 0, 0, 0
        FROM (SELECT Inventory_Id, SubBranch_Id, Interno FROM vw_inv_contado_interno
              UNION
              SELECT Inventory_Id, SubBranch_Id, Interno FROM vw_inv_acerto_interno) k
        WHERE EXISTS     (SELECT 1 FROM stg_estoque_cliente x WHERE x.SubBranch_Id = k.SubBranch_Id)
          AND NOT EXISTS (SELECT 1 FROM stg_estoque_cliente x WHERE x.SubBranch_Id = k.SubBranch_Id AND x.CodigoInterno = k.Interno)
    ) u
    LEFT JOIN vw_inv_contado_interno c ON c.Inventory_Id = u.Inventory_Id AND c.SubBranch_Id = u.SubBranch_Id AND c.Interno = u.Interno
    LEFT JOIN vw_inv_acerto_interno  a ON a.Inventory_Id = u.Inventory_Id AND a.SubBranch_Id = u.SubBranch_Id AND a.Interno = u.Interno
) d;


-- =====================================================================================================
-- 23  vw_inv_endereco_previsto  |  enderecos previstos no arquivo de estoque do cliente
--     Chave = endereco em maiusculas e sem espacos nas pontas (para casar com o endereco do setor).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_endereco_previsto AS
SELECT
    p.Inventory_Id                                                           AS Inventory_Id,
    p.SubBranch_Id                                                           AS SubBranch_Id,
    p.Chave                                                                  AS Chave,
    MIN(p.Endereco)                                                          AS Endereco,
    SUM(p.Qtde)                                                              AS Previsto,
    COUNT(*)                                                                 AS Produtos
FROM (
    SELECT
        sb.Inventory_Id                                                      AS Inventory_Id,
        e.SubBranch_Id                                                       AS SubBranch_Id,
        e.CodigoInterno                                                      AS CodigoInterno,
        UPPER(TRIM(e.Endereco))                                              AS Chave,
        MIN(e.Endereco)                                                      AS Endereco,
        MAX(e.Qtde)                                                          AS Qtde
    FROM stg_estoque_cliente e
    JOIN tbl_subbranch sb ON sb.SubBranch_Id = e.SubBranch_Id
    WHERE e.Endereco <> ''
    GROUP BY sb.Inventory_Id, e.SubBranch_Id, e.CodigoInterno, UPPER(TRIM(e.Endereco))
) p
GROUP BY p.Inventory_Id, p.SubBranch_Id, p.Chave;


-- =====================================================================================================
-- 24  vw_inv_endereco_situacao  |  situacao de cada endereco: previsto x contado
--     Situacao: Contado | EmAndamento | Faltando | ForaDoArquivo (contado mas nao previsto no arquivo)
--     Setores = codigos dos setores que leram o endereco (texto separado por virgula).
-- =====================================================================================================
CREATE OR REPLACE VIEW vw_inv_endereco_situacao AS
SELECT
    z.Inventory_Id                                                           AS Inventory_Id,
    z.SubBranch_Id                                                           AS SubBranch_Id,
    z.Endereco COLLATE utf8mb4_general_ci                                    AS Endereco,
    z.Produtos                                                               AS Produtos,
    z.Previsto                                                               AS Previsto,
    z.Contado                                                                AS Contado,
    CASE WHEN z.Situacao = 'Contado' THEN ROUND(z.Contado - z.Previsto, 3) END AS Diferenca,
    z.Setores COLLATE utf8mb4_general_ci                                     AS Setores,
    z.Contador COLLATE utf8mb4_general_ci                                    AS Contador,
    z.Situacao                                                               AS Situacao
FROM (
    -- Enderecos previstos no arquivo (com ou sem leitura)
    SELECT
        p.Inventory_Id, p.SubBranch_Id, p.Endereco, p.Produtos, p.Previsto,
        COALESCE(s.Contado, 0)                                               AS Contado,
        s.Setores,
        s.Contador,
        CASE
            WHEN s.Chave IS NULL      THEN 'Faltando'
            WHEN s.Processado = 1     THEN 'Contado'
            WHEN s.EmAndamento = 1    THEN 'EmAndamento'
            ELSE 'Faltando'
        END COLLATE utf8mb4_general_ci                                       AS Situacao
    FROM vw_inv_endereco_previsto p
    LEFT JOIN (
        SELECT
            Inventory_Id, SubBranch_Id,
            UPPER(TRIM(Endereco))                                            AS Chave,
            SUM(PecasContadas)                                               AS Contado,
            GROUP_CONCAT(CAST(CodigoSetor AS CHAR CHARACTER SET utf8mb4) ORDER BY CodigoSetor SEPARATOR ', ')    AS Setores,
            GROUP_CONCAT(DISTINCT Contador ORDER BY Contador SEPARATOR ', ') AS Contador,
            MAX(Status = 'Processado')                                       AS Processado,
            MAX(Status IN ('Fechado', 'Aberto'))                             AS EmAndamento
        FROM vw_inv_setor_endereco
        GROUP BY Inventory_Id, SubBranch_Id, UPPER(TRIM(Endereco))
    ) s ON  s.Inventory_Id = p.Inventory_Id
        AND s.SubBranch_Id = p.SubBranch_Id
        AND s.Chave        = p.Chave

    UNION ALL

    -- Enderecos lidos que nao existem no arquivo (so subfiliais com estoque carregado)
    SELECT
        s.Inventory_Id, s.SubBranch_Id, s.Endereco, 0, 0, s.Contado, s.Setores, s.Contador, 'ForaDoArquivo' COLLATE utf8mb4_general_ci
    FROM (
        SELECT
            Inventory_Id, SubBranch_Id,
            UPPER(TRIM(Endereco))                                            AS Chave,
            MIN(Endereco)                                                    AS Endereco,
            SUM(PecasContadas)                                               AS Contado,
            GROUP_CONCAT(CAST(CodigoSetor AS CHAR CHARACTER SET utf8mb4) ORDER BY CodigoSetor SEPARATOR ', ')    AS Setores,
            GROUP_CONCAT(DISTINCT Contador ORDER BY Contador SEPARATOR ', ') AS Contador
        FROM vw_inv_setor_endereco
        GROUP BY Inventory_Id, SubBranch_Id, UPPER(TRIM(Endereco))
    ) s
    WHERE EXISTS     (SELECT 1 FROM stg_estoque_cliente x WHERE x.SubBranch_Id = s.SubBranch_Id)
      AND NOT EXISTS (SELECT 1 FROM vw_inv_endereco_previsto p
                       WHERE p.Inventory_Id = s.Inventory_Id
                         AND p.SubBranch_Id = s.SubBranch_Id
                         AND p.Chave        = s.Chave)
) z;


-- =====================================================================================================
-- LIMPEZA OPCIONAL (views antigas sem uso apos esta revisao). Descomente se quiser remove-las.
-- =====================================================================================================
-- DROP VIEW IF EXISTS vw_inv_setor_itens;           -- absorvida por vw_inv_setor_status
-- DROP VIEW IF EXISTS vw_inv_produto_contado;       -- absorvida por vw_inv_contado_interno
-- DROP VIEW IF EXISTS vw_inv_ean_interno;           -- sem uso
-- DROP VIEW IF EXISTS vw_inv_departamento_interno;  -- sem uso
-- DROP VIEW IF EXISTS vwp1_inventario, vwp1_subfilial, vwp1_setor, vwp1_item, vwp1_historico, vwp1_conferencia_setor, vwp1_conferencia_item;  -- experimento de desempenho (C1)

-- FIM
