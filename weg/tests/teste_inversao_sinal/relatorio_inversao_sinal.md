# Teste de inversao de sinal - MVP WEG/WEGE3

## Objetivo

Verificar se as previsoes dos modelos iniciais apresentam relacao invertida com o target.
A leitura principal e comparar a previsao original com `-previsao` e comparar tambem a regra de decisao original com a regra oposta.

## Configuracao

- Previsoes: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/outputs/previsoes_teste.csv`
- Metricas: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/outputs/metricas_modelos.csv`
- Target: `retorno_excesso_futuro_63p_vs_ibov`
- Retorno WEGE3: `retorno_futuro_63p_preco_bruto`
- Retorno Ibovespa: `ibov_retorno_futuro_63p_aprox`

## Resultado

| Modelo | Acc. sinal original | Acc. sinal invertido | Delta acc. sinal | Acc. decisao original | Acc. decisao invertida | Ret. original | Ret. invertido | Delta ret. |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ridge | 44.4% | 55.6% | 11.1p.p. | 44.4% | 55.6% | 2.6% | 7.0% | 4.4p.p. |
| lasso | 51.9% | 48.1% | -3.7p.p. | 48.1% | 51.9% | 3.7% | 5.9% | 2.2p.p. |
| elastic_net | 51.9% | 48.1% | -3.7p.p. | 48.1% | 51.9% | 3.7% | 5.9% | 2.2p.p. |

## Leitura

- Maior ganho de acuracia por inversao: `ridge` com 11.1p.p.
- Maior ganho de retorno medio por inversao: `ridge` com 4.4p.p.
- Se a inversao melhora acuracia e retorno de forma consistente, ha indicio de sinal economico trocado ou target desalinhado.
- Se a inversao melhora retorno mas piora acuracia, o problema pode estar na calibragem do threshold ou na distribuicao dos retornos, nao necessariamente no sinal do modelo.
- Este teste e diagnostico; nao deve ser usado sozinho para escolher o modelo final.
