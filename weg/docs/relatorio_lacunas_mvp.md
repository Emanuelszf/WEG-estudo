# Relatorio de lacunas para MVP WEG/WEGE3

## Ajustes realizados em ordem de prioridade

1. **B3 filtrada e estruturada**
   - Gerado `b3_acoes_units_vista_candidatas.csv.gz` com 1,412,807 registros candidatos a acoes/units no mercado a vista.
   - Gerado `b3_wege3_diario.csv` com 4,462 pregoes de WEGE3 entre 2008-01-02 e 2025-12-30.
   - Incluidos retornos brutos de preco em 1, 21, 63 e 252 pregoes e alvo futuro de 252 pregoes.

2. **Ajuste de precos por eventos corporativos**
   - Nao foi aplicado, porque as fontes locais nao contem proventos, splits, grupamentos ou fator de ajuste historico.
   - Os datasets marcam `preco_ajustado_disponivel = False` e usam retorno bruto de preco.

3. **Indicadores macro normalizados**
   - Gerado `macro_indicadores_long.csv` com 13,015 observacoes validas.
   - Gerado `macro_indicadores_mensal.csv` com 882 meses normalizados.
   - A Selic diaria foi agregada para media mensal e ultimo valor do mes; series mensais foram alinhadas ao primeiro dia do mes.

4. **Demonstacoes da WEG em formato analitico**
   - Gerado `weg_demonstracoes_long.csv` com 40,045 observacoes em formato longo.
   - Gerado `weg_fundamentos_trimestrais.csv` com 65 trimestres selecionados.
   - Foram extraidos receita, lucro, margens, ativo, patrimonio, caixa operacional, fluxo de investimento/financiamento e dividendos/JCP pagos.

5. **Datas reais de divulgacao de resultados**
   - Gerado `weg_datas_divulgacao_resultados.csv` com 60 datas entre 2T11 e 1T26.
   - Todas as divulgacoes informadas foram tratadas como antes da abertura do mercado.
   - Para o dataset as-of, o preco de referencia passa a ser o fechamento do mesmo pregao da divulgacao ou do proximo pregao disponivel.

6. **Dataset integrado inicial**
   - Gerado `dataset_mvp_wege3_trimestral.csv` com 65 linhas entre 2010-03-31 e 2026-03-31.
   - 59 linhas possuem alvo futuro de 252 pregoes preenchido.
   - Gerado `dataset_mvp_wege3_trimestral_asof_estimado.csv` com 63 linhas point-in-time/as-of.
   - 58 linhas as-of usam data real de divulgacao e 5 usam defasagem estimada.
   - 59 linhas do dataset as-of possuem alvo futuro de 252 pregoes.

## Ausencias relevantes para um MVP

1. **Precos ajustados por proventos e splits**: falta uma fonte de eventos corporativos para transformar retorno de preco em retorno total ajustado.
2. **Cobertura historica completa de datas de divulgacao**: datas reais foram adicionadas de 2T11 em diante; trimestres anteriores ainda usam defasagem estimada.
3. **Fundamentos de outras companhias**: a base fundamentalista esta pronta para WEG, mas nao para todas as acoes brasileiras.
4. **Cadastro mestre de ativos**: falta uma tabela robusta de ticker, empresa, classe, setor, listagem, alteracoes de codigo e encerramentos.
5. **Benchmark e fatores de mercado**: ainda faltam Ibovespa/IBrX, fatores setoriais, premio de risco e dados de liquidez mais tratados.
6. **Dados point-in-time/vintage macro**: os indicadores macro estao como series revisadas, nao como o que era conhecido em cada data historica.
7. **Governanca de qualidade**: faltam testes automatizados de ranges, outliers, duplicidades e reconciliacao periodica com fontes oficiais.

## Escopo recomendado do MVP

Comecar com um MVP de **WEGE3 trimestral**, usando fundamentos da WEG, retornos brutos da B3, macro mensal defasado/ultima observacao disponivel e datas reais de divulgacao sempre que disponiveis. Antes de virar produto, a prioridade deve ser obter precos ajustados e validar a cobertura historica completa de eventos corporativos e datas de divulgacao.

Para reduzir look-ahead bias no MVP, preferir o arquivo `dataset_mvp_wege3_trimestral_asof_estimado.csv`. Apesar do nome legado, ele agora usa datas reais de divulgacao quando disponiveis e so usa a heuristica de 60 dias para ITR/90 dias para 4T nos periodos sem data real.
