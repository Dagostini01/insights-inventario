
GUIA DE IMPLANTAÇÃO E INTEGRAÇÃO — Views e Consultas do Painel de Acompanhamento
Para quem vai colocar as views no banco e ligar as consultas ao painel. Tempo estimado: 10 minutos.

1. Qual arquivo usar
Seu MySQL	Views	Consultas
8.0.22 ou superior (inclui 8.4)	01_VIEWS_MySQL_8.4.sql	03_CONSULTAS_MySQL_8.4.sql
5.7.7 ou superior	02_VIEWS_MySQL_5.7.sql	04_CONSULTAS_MySQL_5.7.sql
Descubra a versão com SELECT VERSION();. Use sempre o par (views + consultas) da mesma versão.

2. Antes de instalar (backup das views atuais)
As views são recriadas com CREATE OR REPLACE: não apagam tabela nem dado. Mesmo assim, guarde as atuais para poder voltar:

mysqldump -u USUARIO -p --no-data --skip-triggers datasite_inventario > backup_views_antes.sql
--no-data grava a estrutura das tabelas e das views, sem dados. Se preferir, guarde só os arquivos antigos (01_views_inventario.sql, 05_views_fase2.sql, 07_modelo_estoque_no_banco.sql, C1_views_banco.sql).

3. Instalar as views
mysql -u USUARIO -p --default-character-set=utf8mb4 < 01_VIEWS_MySQL_8.4.sql
(para 5.7, troque pelo 02_VIEWS_MySQL_5.7.sql). Pode rodar de novo quantas vezes quiser. Conferência rápida:

SELECT COUNT(*) FROM information_schema.views
WHERE table_schema = 'datasite_inventario' AND table_name LIKE 'vw\_inv\_%';
-- 8.4: 25 views | 5.7: 26 views (a vw_inv_setor_leitura existe só no 5.7)
Limpeza opcional: o final do arquivo traz DROP VIEW (comentados) das views antigas que perderam uso. Só descomente depois de validar o painel.

3.1 Requisitos do banco
Usuário com CREATE VIEW e SELECT nas tabelas tbl_* e stg_*.
As tabelas stg_estoque_cliente e stg_carga_cliente precisam existir (mesmo vazias). Sem dados nelas, só as consultas de Departamentos e Endereçamento ficam vazias; todo o resto funciona.
4. Ligar as consultas ao painel
Conexão: abra em utf8mb4. Recomendado rodar SET NAMES utf8mb4; ao conectar. As views já entregam texto com collation fixa, então os filtros de texto (@Status, @Busca) funcionam em qualquer collation de conexão (testado com e sem SET NAMES).
Variáveis: cada consulta usa variáveis de sessão (@InventarioProcesso, @SubBranch, @SetorId, @Status, @Busca, @CustomerId, @Situacao). Defina-as com SET na mesma conexão antes de rodar a consulta. Se o driver usa parâmetros (?), troque cada @Variavel pelo parâmetro.
Paginação: LIMIT/OFFSET não aceitam variável em SQL puro. Troque os números no texto: OFFSET = (página - 1) × tamanho.
Subfilial: rode C22-S1 ao abrir o inventário. Se ConsolidaPorProjeto = 1, use @SubBranch = NULL e esconda o seletor. Se for 0, mostre o seletor (lista em C17-S1) e passe a escolhida em @SubBranch. Trocar de subfilial é só trocar o valor da variável: não abre conexão nova.
Ordem das colunas: as duas primeiras colunas de toda consulta são Inventory_Id e SubBranch_Id. Leia pelo nome da coluna, não pela posição.
Mapa: MAPA_DE_RESULTADOS.md mostra qual consulta alimenta qual pedaço da tela e o que cada uma devolve.
5. Conferir que está certo
Nos Tests existe um conjunto de scripts que compara as consultas com as originais do chefe:

cd Tests
python3 executar_testes.py 8.4      # ou 5.7
Ele precisa de Python 3 com pymysql (pip install pymysql) e de um banco de teste. Não rode contra produção: ele recria as views e executa centenas de consultas. O resultado fica em Tests/dados/ e o resumo em Tests/RELATORIO_DE_TESTES.md.

6. Voltar atrás (rollback)
Restaure as views antigas pelos arquivos originais (ou pelo backup_views_antes.sql do passo 2):

mysql -u USUARIO -p --default-character-set=utf8mb4 datasite_inventario < backup_views_antes.sql
As views revisadas mantêm nome e colunas das originais (verificado view a view). Por isso o painel antigo continua funcionando com elas. Exceções declaradas em LOG_DE_ALTERACOES.md: vw_inv_contado_interno passou a listar só subfiliais com estoque carregado, e quatro views sem uso foram absorvidas ou removidas.

7. Pontos de atenção
Assunto	O que saber
MySQL 5.7	Não tem como empurrar o filtro do inventário para dentro de view agrupada. Por isso cada consulta de cards leva ~0,3 s. Use C16-S1 (todos os cards numa leitura).
Departamentos (DP06)	Lê o estoque do cliente carregado no banco. Com 65 mil produtos leva ~1,3 s no 8.4 e ~3 s no 5.7.
Conexão latin1	Não é suportada: use utf8mb4. Há um caso conhecido (vw_inv_endereco_situacao filtrada por Situacao em conexão latin1 no MySQL 8).
Endereçamento	Sem curadoria do chefe: só sugestões (EN-S1, EN-S2). Nos bancos atuais não há setor com endereço preenchido; foi validado com dados sintéticos.
