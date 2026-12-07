
MAPA DE RESULTADOS DAS CONSULTAS — Painel de Acompanhamento
Mostra, para cada consulta, onde ela aparece na tela, quais colunas devolve e um exemplo real executado no banco de teste (datasite_inventario, 21/11/2026). Os tempos foram medidos na mesma base (inventário 72930, ~168 mil leituras e 65 mil produtos).

1. Como ler
Marca	Significado
C01	consulta selecionada pelo chefe (mesma lógica e mesmo resultado; ficou mais simples)
C01-S1 / CF-S1	sugestão de melhoria, logo abaixo da selecionada no .sql. Só entra se o chefe aprovar
fonte: BANCO	usa só dados que o sistema já grava
fonte: MODELO	precisa do arquivo de estoque/cadastro do cliente carregado em stg_estoque_cliente / stg_carga_cliente
Regra das duas primeiras colunas: toda consulta devolve Inventory_Id e SubBranch_Id. Em cards e gráficos, SubBranch_Id é o escopo pedido (NULL = consolidado do projeto). Em grids de linhas, é a subfilial real de cada linha.

Variáveis de entrada: @InventarioProcesso (vem do QR-Code), @SubBranch (NULL = consolidado ou o SubBranch_Id), @SetorId (setor clicado), @Status, @Busca, @CustomerId, @Situacao.

2. Desenho da tela e de onde vem cada pedaço
┌──────────────────────────── CABEÇALHO ── C15 / C15-S1 (cliente, filial, previstas) ───────────────────────────┐
│  [ trocar subfilial ]  ← C17-S1 (lista)   |  C22-S1 decide se o seletor aparece                              │
├─────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│  ABA: VISÃO GERAL (1ª contagem)                                                                              │
│  ┌────────┐┌────────┐┌────────┐┌────────┐┌────────────┐┌────────────┐┌─────────────┐   ┌─────────────────┐  │
│  │ C01    ││ C02    ││ C03    ││ C04    ││ C05        ││ C06        ││ C08         │   │ C07  gráfico    │  │
│  │ Criados││ Abertos││Contados││ % Cont.││ Itens/setor││ Peças/setor││ Peças cont. │   │ Status setores  │  │
│  └────────┘└────────┘└────────┘└────────┘└─────┬──────┘└─────┬──────┘└─────────────┘   └─────────────────┘  │
│      (todos os cards numa leitura: C16-S1)     │ clique       │ clique                                        │
│                                          grid C00 (SKUs)  grid C00.1 (peças)   [ou C00-S1: os dois juntos]    │
│  ┌── GRID DE SETORES: C14 (+ total e % em C14-S1; base do % em C13) ──────────────────────────────────────┐  │
│  │ SubFilial | Codigo Setor | Inventariante | SKU´s | Peças contadas | Status     ← clique na linha ─┐   │  │
│  └──────────────────────────────────────────────────────────────────────────────────────────────────┼───┘  │
│                                                                                                     ▼      │
│                                                   GRID PRODUTOS DO SETOR: C11 (usa @SetorId)               │
│  COMPARATIVO ENTRE SUBFILIAIS: C23   |   RESUMO COMPLETO: C16 (ou C16-S1)                                    │
├─────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│  ABA: AUDITORIA / DUPLA CONTAGEM                                                                             │
│  2ª contagem: CF01 setores conferidos | CF02 acuracidade | CF03 itens conferidos | CF04 itens c/ diferença   │
│  3ª contagem: CF05 com 3ª contagem   | CF06 pendentes de 3ª            (CF01..CF06 numa leitura: CF-S1)      │
│  Painéis    : CF07 comparação entre contagens | CF09 ACERTO POR CONTADOR (importante) | CF10 grid de setores │
├─────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│  ABA: ENDEREÇAMENTO (sugestão) : EN-S1 cards | EN-S2 grid de endereços                                       │
│  ABA: DEPARTAMENTOS            : DP06 grid por departamento (DP06-S1 = versão mais rápida, MySQL 8)         │
└─────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
Fluxo de cliques
Entrada pelo QR-Code → @InventarioProcesso. Validar acesso com C15-S3, ler o cabeçalho (C15 / C15-S1).
C22-S1 diz se o inventário consolida por projeto (@SubBranch = NULL, sem seletor) ou separa por subfilial (mostrar o seletor com C17-S1 e passar a escolhida em @SubBranch). Trocar de subfilial é só trocar o valor da variável.
Visão Geral: cards C01–C08 (ou C16-S1 de uma vez) e gráfico C07.
Card C05 → grid C00; card C06 → grid C00.1.
Grid C14 → clique no setor → C11 (produtos do setor), passando o Sector_Id da linha em @SetorId.
Aba Auditoria: CF01–CF06, CF07, CF09, CF10. Aba Departamentos: DP06.
3. Catálogo das consultas, com exemplo real
Exemplos: inventário 72930 (St. Marché, 2 subfiliais) para Visão Geral e Departamentos; 74760 para Auditoria (é onde há dupla contagem no banco de teste); 71229 para Endereçamento (endereços de teste sintético). Em Views estão as views lidas pela consulta.

VISAO GERAL (1a contagem)
C01 — Card "Setores Criados"
Card · fonte: BANCO · Quantos setores existem no escopo (consolidado ou subfilial).
Views:
Tempo: original do chefe 0.44s → MySQL 8.4 0.06s · MySQL 5.7 (simulado) 0.34s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Setores
72930	NULL	16
C02 — Card "Setores Abertos"
Card · fonte: BANCO · Setores com transmissao tentada e nao concluida. Devolve 0 quando nao ha nenhum.
Views: vw_inv_setor_status
Tempo: original do chefe 0.46s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Abertos
72930	NULL	0
C03 — Card "Setores Contados"
Card · fonte: BANCO · Setores ja processados (Status = Processado).
Views: vw_inv_setor_status
Tempo: original do chefe 0.40s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.32s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Contados
72930	NULL	9
C04 — Card "% Contados"
Card · fonte: BANCO · Percentual de setores processados sobre o total.
Views: vw_inv_setor_status
Tempo: original do chefe 0.42s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	PercContados
72930	NULL	56.25
C05 — Card "Itens por setor"
Card · fonte: BANCO · Media de SKUs por setor processado. Clique abre o grid C00.
Views: vw_inv_setor_status
Tempo: original do chefe 0.43s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	ItensPorSetor
72930	NULL	49
C06 — Card "Pecas por setor"
Card · fonte: BANCO · Media de pecas por setor processado. Clique abre o grid C00.1.
Views: vw_inv_setor_status
Tempo: original do chefe 0.39s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	PecasPorSetor
72930	NULL	536
C08 — Card "Pecas contadas"
Card · fonte: BANCO · Total de pecas contadas (soma setor a setor, ja arredondada como na consulta do chefe).
Views: vw_inv_setor_status
Tempo: original do chefe 0.39s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.30s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	PecasContadas
72930	NULL	4820.34
C08-S1 — Card "Pecas contadas" (sugestao)
Sugestao · fonte: BANCO · Mesmo card com o total exato e o texto pt_BR pronto.
Views: vw_inv_setor_status
Tempo: original do chefe — → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	PecasContadas	PecasContadasFormatado
72930	NULL	4820.33	4820,33
C07 — Grafico "Status dos setores"
Grafico · fonte: BANCO · Uma linha por status (fatia da pizza/barra).
Views: vw_inv_setor_status
Tempo: original do chefe 0.47s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Status	Setores
72930	NULL	NaoContado	7
72930	NULL	Processado	9
C16 — Resumo completo (todos os cards numa linha)
Card · fonte: BANCO · Lido das views de resumo (consolidado ou por subfilial).
Views: vw_inv_resumo, vw_inv_resumo_subfilial
Tempo: original do chefe 0.40s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.29s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	TotalSetores	Abertos	Processados	Fechados	NaoContados	PercContados	ItensPorSetor	PecasPorSetor	PecasContadas
72930	NULL	16	0	9	0	7	56.25	49	536	4820.328
C16-S1 — Resumo completo (sugestao)
Sugestao · fonte: BANCO · Substitui C01 a C08 e C16 numa leitura so.
Views: vw_inv_setor_status
Tempo: original do chefe — → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.33s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	TotalSetores	Abertos	Processados	Fechados	NaoContados	PercContados	ItensPorSetor	PecasPorSetor	PecasContadas
72930	NULL	16	0	9	0	7	56.25	49	536	4820.328
C13 — Base do % do total contado
Apoio · fonte: BANCO · Soma de pecas do escopo (denominador do percentual de cada setor).
Views: vw_inv_setor_status
Tempo: original do chefe 0.41s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.30s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Total
72930	NULL	4820.328
C15 — Cabecalho da tela
Apoio · fonte: BANCO · Cliente, filial e pecas previstas do cadastro.
Views: tbl_inventory
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	customerid	CustomerName	CustomerBranchName	QtdPecasPrevistas
72930	642	Homologar	Analise de teste 3	2.500,00
C15-S1 — Cabecalho da tela (sugestao)
Sugestao · fonte: BANCO · Cabecalho pela view, com Customer_Id e previsto em numero.
Views: vw_inv_inventario
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Customer_Id	CustomerName	CustomerBranchName	StoreNumber	QtdPecasPrevistas
72930	NULL	642	Homologar	Analise de teste 3	9999	2500
C15-S2 — Inventarios do cliente (sugestao)
Sugestao · fonte: BANCO · Lista os inventarios de um Customer_Id (filtro por cliente).
Views: vw_inv_inventario
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Customer_Id	CustomerBranch_Id	CustomerName	CustomerBranchName	StoreNumber	StartDate	Encerrado
72930	NULL	642	15971	Homologar	Analise de teste 3	9999	2026-12-31	0
71229	NULL	642	15971	Homologar	Analise de teste 3	9999	2026-12-31	0
69234	NULL	642	3963	Homologar	Teste de importacao	1234	2026-12-31	0
(4 linhas; mostradas 3)								
C15-S3 — Validacao de acesso (sugestao)
Sugestao · fonte: BANCO · Permitido = 1 quando o inventario do QR-Code e do cliente logado.
Views: vw_inv_inventario
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Customer_Id	Permitido
72930	NULL	642	1
C23 — Grid "Comparativo entre subfiliais"
Grid · fonte: BANCO · Uma linha por subfilial, inclusive as sem setor.
Views: vw_inv_resumo_subfilial, vw_inv_subfiliais
Tempo: original do chefe 0.50s → MySQL 8.4 0.74s · MySQL 5.7 (simulado) 0.41s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	NomeSubBranch	TotalSetores	Processados	Abertos	Fechados	NaoContados	PercContados	PecasContadas
72930	2243351	St_Marche__Mercado	10	3	0	0	7	30	1242.695
72930	5465667	St._Marche__Fracionados	6	6	0	0	0	100	3577.633
VISAO GERAL | detalhes (grids que abrem dos cards e do grid de setores)
C00 — Grid "SKUs por setor" (detalhe de C05)
Grid · fonte: BANCO · Quantidade de SKUs de cada setor.
Views: vw_inv_setor_produtos
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Setor	Qtd_Sku
72930	2243351	1	47
72930	2243351	2	49
72930	2243351	3	50
(9 linhas; mostradas 3)			
C00.1 — Grid "Pecas por setor" (detalhe de C06)
Grid · fonte: BANCO · Quantidade de pecas de cada setor.
Views: vw_inv_setor_produtos
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Setor	Qtd_Pecas
72930	2243351	1	286.695
72930	2243351	2	450
72930	2243351	3	506
(9 linhas; mostradas 3)			
C00-S1 — Grid SKUs + pecas por setor (sugestao)
Sugestao · fonte: BANCO · C00 e C00.1 juntos, com o Status do setor.
Views: vw_inv_setor_status
Tempo: original do chefe — → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.31s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Setor	Qtd_Sku	Qtd_Pecas	Status
72930	2243351	1	47	286.695	Processado
72930	2243351	2	49	450	Processado
72930	2243351	3	50	506	Processado
(9 linhas; mostradas 3)					
C14 — Grid "Setores" (uma pagina)
Grid · fonte: BANCO · Colunas ja com os nomes pedidos: SubFilial, Codigo Setor, Inventariante, SKU´s, Peças contadas, Status.
Views: vw_inv_setor_status
Tempo: original do chefe 0.38s → MySQL 8.4 0.05s · MySQL 5.7 (simulado) 0.34s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	SubFilial	Sector_Id	Codigo Setor	Inventariante	SKU´s	Peças contadas	Status
72930	2243351	St_Marche__Mercado	feb84387-75ab-44c7-bb5c-14ee…	1	1.1 - Marcelo Fagundes Calde…	47	286.695	Processado
72930	2243351	St_Marche__Mercado	60d6b201-b2e7-4cd6-8826-971b…	2	1.1 - Marcelo Fagundes Calde…	49	450	Processado
72930	2243351	St_Marche__Mercado	8aec0b0f-d0ac-4a8c-b19c-16e6…	3	1.1 - Marcelo Fagundes Calde…	50	506	Processado
(10 linhas; mostradas 3)								
C14-S1 — Grid "Setores" com total e % (sugestao)
Sugestao · fonte: BANCO · Mesma pagina + TotalFiltrado + PercDoTotal (so MySQL 8).
Views: vw_inv_setor_status
Tempo: original do chefe — → MySQL 8.4 0.05s · MySQL 5.7 (simulado) —

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	SubFilial	Sector_Id	Codigo Setor	Inventariante	SKU´s	Peças contadas	Status	PercDoTotal	TotalFiltrado	PecasEscopo
72930	2243351	St_Marche__Mercado	feb84387-75ab-44c7-bb5c-14ee…	1	1.1 - Marcelo Fagundes Calde…	47	286.695	Processado	5.95	16	4820.328
72930	2243351	St_Marche__Mercado	60d6b201-b2e7-4cd6-8826-971b…	2	1.1 - Marcelo Fagundes Calde…	49	450	Processado	9.34	16	4820.328
72930	2243351	St_Marche__Mercado	8aec0b0f-d0ac-4a8c-b19c-16e6…	3	1.1 - Marcelo Fagundes Calde…	50	506	Processado	10.5	16	4820.328
(10 linhas; mostradas 3)											
C11 — Grid "Produtos do setor" (clique no setor)
Grid · fonte: BANCO · Codigos lidos no setor e suas pecas. Usa @SetorId do setor clicado em C14.
Views: vw_inv_setor_produtos
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Sector_Id	CodigoSetor	Codigo	PecasContadas
72930	2243351	feb84387-75ab-44c7-bb5c-14ee…	1	7896053800451	38
72930	2243351	feb84387-75ab-44c7-bb5c-14ee…	1	7622300992286	28
72930	2243351	feb84387-75ab-44c7-bb5c-14ee…	1	7895800481004	27
(47 linhas; mostradas 3)					
AUDITORIA / DUPLA CONTAGEM | 2a contagem
CF01 — Card "Setores conferidos"
Card · fonte: BANCO · Setores com dupla contagem x setores processados.
Views: vw_inv_conferencia_setor, vw_inv_tipo_conferencia
Tempo: original do chefe 0.02s → MySQL 8.4 0.02s · MySQL 5.7 (simulado) 0.02s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	SetoresConferidos	SetoresProcessados
74760	NULL	91	689
CF02 — Card "Acuracidade media"
Card · fonte: BANCO · Media simples e media ponderada pelo numero de itens.
Views: vw_inv_conferencia_setor
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	AcuracidadeMedia	AcuracidadePonderada
74760	NULL	88.12	85.64
CF03 — Card "Itens conferidos"
Card · fonte: BANCO · Itens que tem 1a e 2a contagem.
Views: vw_inv_conferencia_item
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	ItensConferidos
74760	NULL	592
CF04 — Card "Itens com diferenca"
Card · fonte: BANCO · Itens em que a 1a e a 2a contagem diferem.
Views: vw_inv_conferencia_item
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	ItensComDiferenca	ItensConferidos
74760	NULL	149	592
AUDITORIA / DUPLA CONTAGEM | 3a contagem
CF05 — Card "Com 3a contagem"
Card · fonte: BANCO · Itens que precisaram de 3a contagem e quantos vieram do coletor.
Views: vw_inv_conferencia_item
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	ComTerceira	RecontadosPeloColetor
74760	NULL	18	43
CF06 — Card "Pendentes de 3a"
Card · fonte: BANCO · Itens sem valor final e 3as contagens sem subfilial definida.
Views: vw_inv_conferencia_item
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	PendentesDe3a	TerceiraSemSubbranch
74760	NULL	7	0
CF-S1 — Cards CF01 a CF06 (sugestao)
Sugestao · fonte: BANCO · Todos os cards da aba numa leitura so.
Views: vw_inv_conferencia_item, vw_inv_conferencia_setor, vw_inv_tipo_conferencia
Tempo: original do chefe — → MySQL 8.4 0.02s · MySQL 5.7 (simulado) 0.02s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	SetoresConferidos	SetoresProcessados	AcuracidadeMedia	AcuracidadePonderada	ItensConferidos	ItensComDiferenca	ComTerceira	RecontadosPeloColetor	PendentesDe3a	TerceiraSemSubbranch
74760	NULL	91	689	88.12	85.64	592	149	18	43	7	0
AUDITORIA / DUPLA CONTAGEM | paineis e grid
CF07 — Painel "Comparacao entre contagens"
Grafico · fonte: BANCO · Quantos itens por resultado (Iguais, Ambas, Primeira, Segunda, Nenhuma, Pendente).
Views: vw_inv_conferencia_item
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	Resultado	Itens
74760	NULL	Primeira	84
74760	NULL	Iguais	442
74760	NULL	Nenhuma	8
(5 linhas; mostradas 3)			
CF09 — Painel "Acerto por contador" *** informacao muito importante ***
Painel · fonte: BANCO · Percentual de acerto de cada contador (quando a contagem dele prevaleceu).
Views: vw_inv_conferencia_contador
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	Contador	Setores	Itens	Corretos	Decididos	PercAcerto
74760	NULL	kevynn	4	133	133	133	100
74760	NULL	3.1 - Vanessa Guedes Gomes	2	18	18	18	100
74760	NULL	Mouad	1	17	17	17	100
(10 linhas; mostradas 3)							
CF10 — Grid "Setores conferidos"
Grid · fonte: BANCO · Um setor por linha, com 1a e 2a contagem, diferenca, acuracidade e Situacao.
Views: vw_inv_conferencia_setor_situacao
Tempo: original do chefe 0.00s → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 74760):

Inventory_Id	SubBranch_Id	CodigoSetor	Endereco	Qtd1	Qtd2	Diferenca	ItensComDiferenca	PercAcuracidade	Contador1	Contador2	Contador3	Situacao
74760	9708241	3500	NULL	308	308	0	3	27.6	3.1 - Mouad Bouhouch	Tauã	kevynn	Pendente
74760	9708241	3502	NULL	91	91	0	0	78.02	3.1 - Mouad Bouhouch	vaness	Danilo	Ok
74760	9708241	3510	NULL	46	46	0	0	100	3.1 - Taua Godoy Camara Fran…	vaness	NULL	Ok
(15 linhas; mostradas 3)												
ENDERECAMENTO | secao sem curadoria (so sugestao; exemplo com dados de teste sinteticos)
EN-S1 — Cards do Enderecamento (sugestao)
Sugestao · fonte: MODELO · Previstos, contados, em andamento, faltando, % e pecas.
Views: vw_inv_endereco_situacao
Tempo: original do chefe — → MySQL 8.4 0.07s · MySQL 5.7 (simulado) 0.07s

Exemplo (inventário 71229):

Inventory_Id	SubBranch_Id	EnderecosPrevistos	Contados	EmAndamento	Faltando	PercEnderecosContados	PecasPrevistasAContar	PrevistoDosContados	ContadoDosContados
71229	NULL	1590	2	0	1588	0.13	33779	38	12370
EN-S2 — Grid "Enderecos" (sugestao)
Sugestao · fonte: MODELO · Cada endereco com previsto x contado e situacao.
Views: vw_inv_endereco_situacao
Tempo: original do chefe — → MySQL 8.4 0.12s · MySQL 5.7 (simulado) 0.12s

Exemplo (inventário 71229):

Inventory_Id	SubBranch_Id	Endereco	Produtos	Previsto	Contado	Diferenca	Setores	Contador	Situacao
71229	4480028	A-01-01	3	74	0	NULL	NULL	NULL	Faltando
71229	4480028	A-01-02	3	41	0	NULL	NULL	NULL	Faltando
71229	4480028	A-01-03	3	86	0	NULL	NULL	NULL	Faltando
(15 linhas; mostradas 3)									
DEPARTAMENTOS | fonte: MODELO (arquivo de estoque do cliente)
DP06 — Grid "Por departamento"
Grid · fonte: MODELO · Totais e percentuais de cada departamento.
Views: vw_inv_divergencia_produto
Tempo: original do chefe 7.81s → MySQL 8.4 2.70s · MySQL 5.7 (simulado) 2.52s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Departamento	Produtos	PecasPrevistas	PercDoPrevisto	PecasContadas	PercDoContado	PercContado	Diferenca	PercProdutosDivergentes	ProdutosContados	ProdutosDivergentes	ValorLiquido	Acertos	PecasPrevistasDosContados	ValorContado	ValorPrevistoDosContados	NaoContadosValor
72930	NULL	S0H03 Mercearia	21756	95605.974	31.7	577	11.97	0.6	-95028.974	19.71	55	4289	-1052120.38	0	1146	6172.04	12212.41	1046080.01
72930	NULL	S0J03 Utilidade	1485	58032	19.24	0	0	0	-58032	10.37	0	154	-22368.89	0	NULL	0	NULL	22368.89
72930	NULL	S0F01 Insumo	3978	31384.982	10.41	0	0	0	-31384.982	4.07	0	162	-505729.3	0	NULL	0	NULL	505729.29
(23 linhas; mostradas 3)																		
DP06-S1 — Grid "Por departamento" (sugestao)
Sugestao · fonte: MODELO · Mesmo resultado lendo a view de produtos uma vez (so MySQL 8).
Views: vw_inv_divergencia_produto
Tempo: original do chefe — → MySQL 8.4 1.36s · MySQL 5.7 (simulado) —

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	Departamento	Produtos	PecasPrevistas	PercDoPrevisto	PecasContadas	PercDoContado	PercContado	Diferenca	PercProdutosDivergentes	ProdutosContados	ProdutosDivergentes	ValorLiquido	Acertos	PecasPrevistasDosContados	ValorContado	ValorPrevistoDosContados	NaoContadosValor
72930	NULL	S0H03 Mercearia	21756	95605.974	31.7	577	11.97	0.6	-95028.974	19.71	55	4289	-1052120.38	0	1146	6172.04	12212.41	1046080.01
72930	NULL	S0J03 Utilidade	1485	58032	19.24	0	0	0	-58032	10.37	0	154	-22368.89	0	NULL	0	NULL	22368.89
72930	NULL	S0F01 Insumo	3978	31384.982	10.41	0	0	0	-31384.982	4.07	0	162	-505729.3	0	NULL	0	NULL	505729.29
(23 linhas; mostradas 3)																		
APOIO | seletor de subfilial (sugestao)
C22-S1 — Modo do projeto
Sugestao · fonte: BANCO · Consolida por projeto (esconde o seletor) ou separa por subfilial.
Views: vw_inv_subfiliais
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	ConsolidaPorProjeto	Modo	Subfiliais	Algoritmo
72930	NULL	1	Consolidado por projeto	2	Regras_Especificas_STMarche
C17-S1 — Lista "trocar subfilial"
Sugestao · fonte: BANCO · As subfiliais do inventario.
Views: vw_inv_subfiliais
Tempo: original do chefe — → MySQL 8.4 0.00s · MySQL 5.7 (simulado) 0.00s

Exemplo (inventário 72930):

Inventory_Id	SubBranch_Id	CodigoSubBranch	NomeSubBranch	ConsolidaPorProjeto	Algoritmo	Setores	SetoresProcessados
72930	2243351	14276	St_Marche__Mercado	1	Regras_Especificas_STMarche	10	3
72930	5465667	14278	St._Marche__Fracionados	1	Regras_Especificas_STMarche	6	6
