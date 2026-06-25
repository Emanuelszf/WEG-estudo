# Relatorio metodologico das variaveis da base MVP WEG/WEGE3

Base documentada: `weg/output/dataset_mvp_wege3_trimestral_asof_estimado.csv`

Gerado para a base as-of atualizada com datas reais de divulgacao de resultados. A base final tem 63 linhas trimestrais, das quais 59 possuem alvo futuro de 252 pregoes preenchido. O arquivo preserva o nome `asof_estimado` por compatibilidade, mas agora usa datas reais de divulgacao quando disponiveis e usa estimativa apenas para trimestres sem data real.

## Regras gerais de construcao

- Unidade de observacao: trimestre fiscal da WEG, observado a partir da data em que o mercado poderia conhecer o resultado.
- Data as-of: para resultados divulgados antes da abertura, usa-se o fechamento do proprio pregao de divulgacao; se nao houver pregao nessa data, usa-se o proximo pregao disponivel.
- Precos: COTAHIST/B3 de WEGE3, sem ajuste por dividendos, splits, grupamentos ou outros eventos corporativos.
- Macro: series mensais alinhadas pela ultima observacao mensal disponivel ate a data as-of.
- Fundamentos: demonstracoes financeiras da WEG extraidas da planilha `weg/Demostracoes Financeiras em Excel.xlsx`.
- Variavel alvo: `retorno_futuro_252p_preco_bruto`. Ela deve ser usada como `y`, nao como variavel explicativa.
- Principal risco metodologico remanescente: precos nao ajustados por proventos e uso de series macro revisadas, nao vintages point-in-time.

## Resumo de cobertura

| Grupo | Variaveis | Cobertura principal |
|---|---:|---|
| Controle temporal/as-of | 9 | 63/63, exceto `data_divulgacao_resultado` com 58/63 |
| Preco e retornos B3 | 7 | 63/63, exceto alvo futuro com 59/63 |
| Fundamentos contabeis | 14 | 63/63 |
| Indicadores derivados | 7 | margens/ROE/CFO 63/63; TTM 60/63 |
| Macro | 10 | 63/63 |

## Variaveis de controle temporal e auditoria as-of

| Variavel | Metodo de calculo | Metrica | Tempo | Cobertura | Pros | Contras |
|---|---|---|---|---:|---|---|
| `periodo` | Rotulo fiscal extraido da planilha da WEG, no padrao trimestre-ano, ex. `2T11`. | Identificador categorico | Trimestral | 63/63 | Facilita auditoria e conciliacao com releases. | Nao e numerico; nao deve entrar cru no modelo sem codificacao. |
| `data_periodo` | Data de encerramento do trimestre derivada do rotulo fiscal: 1T=31/03, 2T=30/06, 3T=30/09, 4T=31/12. | Data calendario | Trimestral | 63/63 | Ancora fundamentos ao periodo economico correto. | Nao representa a data em que o mercado conhecia o resultado. |
| `data_disponibilidade_fundamentos` | Data real de divulgacao quando disponivel; caso contrario, `data_periodo + 60 dias` para 1T/2T/3T e `data_periodo + 90 dias` para 4T. | Data calendario | Evento/trimestral | 63/63 | Reduz look-ahead bias na modelagem. | Cinco linhas antigas ainda usam estimativa, nao data real. |
| `data_disponibilidade_estimada` | Campo legado igual a `data_disponibilidade_fundamentos` na base atual. | Data calendario | Evento/trimestral | 63/63 | Mantem compatibilidade com versoes anteriores da base. | Nome pode confundir, pois varias linhas agora usam data real. |
| `data_divulgacao_resultado` | Data real informada de divulgacao do resultado, preenchida apenas quando existe dado real validado no pipeline. | Data calendario | Evento/trimestral | 58/63 | Permite auditoria point-in-time clara. | Ausente nos trimestres antes de 2T11. |
| `divulgacao_antes_abertura` | `True` para datas reais informadas como antes da abertura; `False` nas linhas sem data real. | Booleano | Evento/trimestral | 63/63 | Define corretamente que o fechamento do mesmo dia ja incorpora a informacao. | Nas linhas estimadas, `False` significa ausencia de data real, nao necessariamente divulgacao apos o fechamento. |
| `defasagem_fundamentos_dias` | Diferenca em dias entre `data_periodo` e `data_disponibilidade_fundamentos`. | Numero de dias | Trimestral | 63/63 | Mede o atraso informacional do resultado. | Pode variar por calendario e por estimativa; nao mede atraso em dias uteis. |
| `criterio_disponibilidade_fundamentos` | Texto gerado pelo script indicando se a linha usa data real antes da abertura ou heuristica de 60/90 dias. | Categoria/texto | Trimestral | 63/63 | Ajuda a filtrar ou auditar linhas estimadas. | Nao e variavel quantitativa; nao deve entrar no modelo. |
| `fundamentos_conhecidos_na_data_periodo` | Status textual: `data_real_divulgacao_antes_abertura` ou `estimado_com_defasagem_conservadora`. | Categoria/texto | Trimestral | 63/63 | Deixa explicito o nivel de confianca point-in-time. | Redundante com `criterio_disponibilidade_fundamentos`. |

## Variaveis de preco, retorno e alvo

| Variavel | Metodo de calculo | Metrica | Tempo | Cobertura | Pros | Contras |
|---|---|---|---|---:|---|---|
| `data_preco_ref` | Primeiro pregao da B3 em ou apos `data_disponibilidade_fundamentos`. Para divulgacao antes da abertura, normalmente e a propria data da divulgacao. | Data de pregao | Diario, amostrado no trimestre | 63/63 | Evita usar preco anterior ao conhecimento do resultado. | Pode incorporar reacao de mercado do mesmo dia, o que e correto para uma decisao ao fechamento, mas nao para uma decisao na abertura. |
| `preco_fechamento_b3` | Preco de fechamento de WEGE3 na `data_preco_ref`, extraido do COTAHIST. | R$/acao, preco bruto | Diario | 63/63 | Base objetiva para retorno e valuation de mercado. | Nao ajustado por dividendos, splits ou grupamentos. |
| `retorno_21p_preco_bruto` | `preco_fechamento_t / preco_fechamento_t-21 - 1`, usando 21 pregoes anteriores. | Retorno percentual decimal | Diario, janela aprox. 1 mes | 63/63 | Captura momentum recente de curto prazo. | Pode ser ruido de mercado e e sensivel a eventos pontuais. |
| `retorno_63p_preco_bruto` | `preco_fechamento_t / preco_fechamento_t-63 - 1`, usando 63 pregoes anteriores. | Retorno percentual decimal | Diario, janela aprox. 3 meses | 63/63 | Captura tendencia de medio prazo compativel com ciclo trimestral. | Pode se sobrepor aos efeitos do proprio resultado divulgado. |
| `retorno_252p_preco_bruto` | `preco_fechamento_t / preco_fechamento_t-252 - 1`, usando 252 pregoes anteriores. | Retorno percentual decimal | Diario, janela aprox. 12 meses | 63/63 | Captura momentum anual e ciclo de mercado. | Retorno bruto subestima retorno total quando ha dividendos relevantes. |
| `data_futuro_252p` | Data do pregao localizado 252 pregoes depois de `data_preco_ref`. | Data de pregao | Diario, horizonte aprox. 12 meses | 59/63 | Define claramente o horizonte do alvo. | Ultimos trimestres nao possuem futuro observado. |
| `retorno_futuro_252p_preco_bruto` | `preco_fechamento_t+252 / preco_fechamento_t - 1`. | Retorno percentual decimal; alvo do modelo | Diario, horizonte aprox. 12 meses | 59/63 | Alvo simples, direto e alinhado a horizonte de relatorio de equity research. | Nao inclui dividendos; nao deve ser usado como variavel explicativa. |
| `preco_ajustado_disponivel` | Marcado como `False` porque a base local nao contem fatores de ajuste historicos. | Booleano de qualidade | Diario | 63/63 | Deixa transparente a limitacao do retorno. | Indica que os retornos nao sao retorno total ajustado. |

## Fundamentos contabeis extraidos da WEG

Observacao de unidade: os valores monetarios foram preservados na unidade da planilha de origem. Pela escala das demonstracoes, devem ser tratados como R$ mil ate validacao final da fonte.

| Variavel | Metodo de calculo | Metrica | Tempo | Cobertura | Pros | Contras |
|---|---|---|---|---:|---|---|
| `ativo_total` | Conta `Ativo Total` da aba `Balanco - Consolidado`. | Valor contabil, provavelmente R$ mil | Trimestral, posicao de balanco | 63/63 | Mede tamanho e escala da companhia. | Nivel absoluto tende a ter tendencia; pode precisar de normalizacao. |
| `caixa_equivalentes` | Conta `Caixa e Equivalentes de Caixa` da aba `Balanco - Consolidado`. | Valor contabil, provavelmente R$ mil | Trimestral, posicao de balanco | 63/63 | Captura liquidez financeira. | Pode oscilar por sazonalidade de caixa e decisoes temporarias de capital. |
| `patrimonio_liquido` | Conta `Patrimonio Liquido Consolidado` da aba `Balanco - Consolidado`. | Valor contabil, provavelmente R$ mil | Trimestral, posicao de balanco | 63/63 | Base para ROE e estrutura de capital. | Valor contabil pode ficar defasado em relacao ao valor economico. |
| `receita_liquida` | Conta `Receita de Venda de Bens e/ou Servicos` da aba `DRE - Consolidado`. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Principal proxy de crescimento operacional. | Nivel absoluto mistura crescimento real, inflacao, cambio e aquisicoes. |
| `custo_produtos_servicos` | Conta `Custo dos Bens e/ou Servicos Vendidos` da aba `DRE - Consolidado`. Mantem o sinal da planilha, normalmente negativo. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Permite medir pressao de custo e margem bruta. | Sinal negativo exige cuidado em modelos e graficos. |
| `resultado_bruto` | Conta `Resultado Bruto` da aba `DRE - Consolidado`. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Resume receita menos custo direto. | Ainda nao desconta despesas operacionais e financeiras. |
| `ebit` | Conta `Resultado Antes do Resultado Financeiro e dos Tributos` da aba `DRE - Consolidado`. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Mede lucro operacional antes de estrutura financeira e impostos. | Pode conter itens nao recorrentes dependendo da classificacao contabil. |
| `resultado_financeiro` | Conta `Resultado Financeiro` da aba `DRE - Consolidado`. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Captura efeito de juros, caixa, divida e cambio financeiro. | Pode ser volatil e menos ligado ao negocio operacional. |
| `lucro_liquido` | Conta `Lucro/Prejuizo Consolidado do Periodo` da aba `DRE - Consolidado`. | Valor de resultado, provavelmente R$ mil | Trimestral | 63/63 | Principal medida de rentabilidade para acionista. | Pode ser afetado por nao recorrentes e efeitos contabeis. |
| `cfo` | Conta `Caixa Liquido Atividades Operacionais` da aba `Fluxo de Caixa - Consolidado`. | Fluxo de caixa, provavelmente R$ mil | Trimestral conforme pipeline | 63/63 | Mede conversao de lucro em caixa operacional. | E necessario validar se a fonte esta em base trimestral ou acumulada no ano; se acumulada, deve ser de-acumulada. |
| `cfi` | Conta `Caixa Liquido Atividades de Investimento` da aba `Fluxo de Caixa - Consolidado`. | Fluxo de caixa, provavelmente R$ mil | Trimestral conforme pipeline | 63/63 | Captura investimentos, aquisicoes e aplicacoes. | Sinal e composicao podem variar; nao separa capex de outros investimentos. |
| `capex_imobilizado_fluxo` | Conta `Imobilizado` da aba `Fluxo de Caixa - Consolidado`. | Fluxo de caixa, provavelmente R$ mil | Trimestral conforme pipeline | 63/63 | Aproxima investimento em ativo fixo. | Pode vir com sinal negativo e nao captura todo investimento estrategico. |
| `cff` | Conta `Caixa Liquido Atividades de Financiamento` da aba `Fluxo de Caixa - Consolidado`. | Fluxo de caixa, provavelmente R$ mil | Trimestral conforme pipeline | 63/63 | Ajuda a identificar captacoes, amortizacoes e remuneracao ao acionista. | Mistura varias decisoes financeiras numa unica conta. |
| `dividendos_jcp_pagos` | Conta `Pagamento de Dividendos/Juros s/ Capital Proprio` da aba `Fluxo de Caixa - Consolidado`. | Fluxo de caixa, provavelmente R$ mil | Trimestral conforme pipeline | 63/63 | Mede distribuicao efetiva ao acionista. | Como o preco nao esta ajustado por dividendos, pode haver desalinhamento entre retorno e proventos. |

## Indicadores derivados de fundamentos

| Variavel | Metodo de calculo | Metrica | Tempo | Cobertura | Pros | Contras |
|---|---|---|---|---:|---|---|
| `margem_bruta` | `resultado_bruto / receita_liquida`. | Razao decimal | Trimestral | 63/63 | Mede eficiencia industrial e poder de preco. | Sensivel a mix, cambio e ciclos de materias-primas. |
| `margem_liquida` | `lucro_liquido / receita_liquida`. | Razao decimal | Trimestral | 63/63 | Resume rentabilidade final sobre vendas. | Mistura fatores operacionais, financeiros e fiscais. |
| `roe_trimestral_simples` | `lucro_liquido / patrimonio_liquido`. | Razao decimal, nao anualizada | Trimestral | 63/63 | Mede retorno contabil sobre capital proprio. | Por ser trimestral simples, nao deve ser comparado diretamente com ROE anual. |
| `cfo_sobre_receita` | `cfo / receita_liquida`. | Razao decimal | Trimestral conforme pipeline | 63/63 | Mede conversao de receita em caixa operacional. | Pode ser distorcido se CFO estiver acumulado no ano ou por capital de giro sazonal. |
| `receita_liquida_ttm` | Soma da `receita_liquida` dos ultimos 4 trimestres, incluindo o atual. | Valor TTM, provavelmente R$ mil | Trimestral com janela 12 meses | 60/63 | Reduz sazonalidade e aproxima receita anualizada. | Perde os tres primeiros trimestres e cria sobreposicao serial. |
| `lucro_liquido_ttm` | Soma do `lucro_liquido` dos ultimos 4 trimestres, incluindo o atual. | Valor TTM, provavelmente R$ mil | Trimestral com janela 12 meses | 60/63 | Melhor proxy anual de lucro que um trimestre isolado. | Pode suavizar viradas rapidas de ciclo. |
| `cfo_ttm` | Soma do `cfo` dos ultimos 4 trimestres, incluindo o atual. | Valor TTM, provavelmente R$ mil | Trimestral com janela 12 meses | 60/63 | Suaviza sazonalidade de caixa. | Depende criticamente de o CFO de origem estar em base trimestral, nao acumulada. |

## Variaveis macroeconomicas

| Variavel | Metodo de calculo | Metrica | Tempo | Cobertura | Pros | Contras |
|---|---|---|---|---:|---|---|
| `data_macro_ref` | Ultima data mensal disponivel menor ou igual a `data_disponibilidade_fundamentos`. | Data mensal | Mensal, amostrado no trimestre | 63/63 | Evita usar dado macro posterior ao as-of. | Usa serie revisada; nao garante vintage conhecido na epoca. |
| `macro_cambio_comercial_media` | Serie mensal `Taxa de cambio - R$ / US$ - comercial - compra - media`, alinhada pela ultima observacao disponivel. | R$/US$ | Mensal | 63/63 | Importante para WEG por exposicao internacional e conversao de receitas. | Nivel do cambio pode ser nao estacionario; talvez usar variacao seja melhor. |
| `macro_expec_ipca_12meses` | Serie mensal `Expectativa media de Inflacao - IPCA - proximos doze meses`. | % a.a. | Mensal | 63/63 | Captura expectativas, nao apenas inflacao realizada. | Fonte revisada/compilada; pode nao refletir exatamente o vintage conhecido no dia. |
| `macro_exportacao` | Serie mensal de exportacoes do balanco de pagamentos, preservada na unidade da fonte; valores indicam escala de US$ milhoes. | US$, provavelmente US$ milhoes | Mensal | 63/63 | Boa proxy de ciclo externo/demanda global. | Serie agregada do Brasil, nao especifica do setor da WEG. |
| `macro_ibcbr` | Serie mensal do IBC-Br. | Indice de atividade | Mensal | 63/63 | Proxy ampla de atividade economica brasileira. | WEG tem exposicao global; IBC-Br captura apenas Brasil. |
| `macro_ipca_12meses` | IPCA geral acumulado em 12 meses. | % a.a. | Mensal | 63/63 | Mede inflacao realizada e ambiente nominal. | Pode capturar informacao atrasada frente a expectativas. |
| `macro_juros_selic_over_dias_com_valor` | Numero de observacoes diarias da Selic Over usadas no mes. | Contagem de dias | Mensal derivado de serie diaria | 63/63 | Variavel de qualidade para agregacao da Selic. | Nao e variavel economica relevante para previsao; evitar como feature principal. |
| `macro_juros_selic_over_media_mes` | Media aritmetica das observacoes diarias de Selic Over dentro do mes. | % a.a. | Diaria agregada para mensal | 63/63 | Resume custo de oportunidade no mes. | Media mensal pode esconder mudancas no fim do mes. |
| `macro_juros_selic_over_ultimo_mes` | Ultima observacao diaria de Selic Over dentro do mes. | % a.a. | Diaria agregada para mensal | 63/63 | Melhor proxy do nivel de juros vigente no fechamento do mes. | Pode ser sensivel a um unico dia e a calendario. |
| `macro_producao_bens_capital` | Serie mensal de producao industrial de bens de capital, indice media 2022=100. | Indice, 2022=100 | Mensal | 63/63 | Relevante para demanda por equipamentos e ciclo industrial. | Serie brasileira; pode nao refletir demanda externa da WEG. |
| `macro_producao_industrial_geral` | Serie mensal de producao industrial geral, indice media 2022=100. | Indice, 2022=100 | Mensal | 63/63 | Proxy ampla de ciclo industrial domestico. | Pode ser redundante com IBC-Br e bens de capital. |

## Variaveis recomendadas para o primeiro Elastic Net

Usar como alvo:

- `retorno_futuro_252p_preco_bruto`

Usar inicialmente como features numericas:

- Retornos passados: `retorno_21p_preco_bruto`, `retorno_63p_preco_bruto`, `retorno_252p_preco_bruto`
- Rentabilidade e eficiencia: `margem_bruta`, `margem_liquida`, `roe_trimestral_simples`, `cfo_sobre_receita`
- Escala/TTM: `receita_liquida_ttm`, `lucro_liquido_ttm`, `cfo_ttm`
- Macro: `macro_cambio_comercial_media`, `macro_expec_ipca_12meses`, `macro_exportacao`, `macro_ibcbr`, `macro_ipca_12meses`, `macro_juros_selic_over_media_mes`, `macro_producao_bens_capital`, `macro_producao_industrial_geral`

Evitar como features no primeiro modelo:

- Campos de texto, datas e flags de auditoria: `periodo`, `data_periodo`, `data_disponibilidade_fundamentos`, `data_disponibilidade_estimada`, `data_divulgacao_resultado`, `criterio_disponibilidade_fundamentos`, `fundamentos_conhecidos_na_data_periodo`.
- `retorno_futuro_252p_preco_bruto` e `data_futuro_252p`, pois sao alvo/futuro.
- `macro_juros_selic_over_dias_com_valor`, pois e uma contagem de qualidade da serie, nao uma variavel economica central.
- `preco_ajustado_disponivel`, pois e constante `False` na base atual.

## Pontos de melhoria antes de producao

1. Obter precos ajustados ou fatores corporativos para transformar retorno de preco bruto em retorno total ajustado.
2. Validar a unidade monetaria exata das demonstracoes da WEG e documentar se os valores estao em R$, R$ mil ou outra escala.
3. Confirmar se as contas de fluxo de caixa da planilha estao em base trimestral ou acumulada no ano; se forem acumuladas, de-acumular antes de calcular TTM.
4. Substituir series macro revisadas por vintages point-in-time quando o objetivo for backtest rigoroso.
5. Adicionar benchmark de mercado, como Ibovespa/IBrX, para separar alfa especifico de movimento de mercado.
