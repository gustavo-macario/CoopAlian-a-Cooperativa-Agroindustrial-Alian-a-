-- 1. Ranking de Produtividade Regional
-- A diretoria quer premiar os maiores produtores. Liste os top 3 cooperados que mais entregaram soja (em quantidade de sacas) no ano de 2024, particionando esse ranking por região.

with soma as (
select c.nome_produtor, r.nome_regiao,
sum(es.quantidade) as total
from cooperado c
join entrega_safra es on c.id_cooperado = es.id_cooperado
join regiao r on c.id_regiao = r.id_regiao
where substr(data_entrega, 1, 4) = '2024'
group by c.nome_produtor, r.nome_regiao
),
ordenando as (
select nome_produtor,nome_regiao, total,
row_number() over (PARTITION BY nome_regiao order by total desc) as rank
from soma
)
select nome_produtor,nome_regiao,total 
from ordenando
where rank <= 3
order by nome_regiao, rank;



-- 2. Análise de Inadimplência Oculta
-- O time de risco solicitou um relatório das parcelas vencidas e não pagas. Calcule o valor total em aberto por perfil de produtor (Pequeno, Médio, Grande). 
-- Considere apenas parcelas com data_vencimento inferior à data de hoje ('2024-08-01' para simulação) onde o valor_pago é nulo.

select co.perfil_produtor,
sum(pc.valor_parcela) as vencidas_nao_pagas
from cooperado co
join contrato_credito cc on co.id_cooperado = cc.id_cooperado
join parcela_credito pc on cc.id_contrato = pc.id_contrato
where pc.data_vencimento < '2024-08-01' 
and pc.valor_pago is null
group by co.perfil_produtor;



-- 3. Ticket Médio e Variação com Window Functions
-- Qual é a diferença entre o valor do contrato de crédito de cada cooperado e a média dos contratos emitidos na mesma região? Exiba o nome do produtor, o valor do seu contrato,
-- a média da região e o valor da diferença.

with conta as (
select co.nome_produtor, cc.valor_principal, r.nome_regiao,
round(avg(cc.valor_principal) over (partition by r.nome_regiao),2) media_regiao
from cooperado co
join contrato_credito cc on co.id_cooperado = cc.id_cooperado
join regiao r on co.id_regiao = r.id_regiao
)
select *,
round(valor_principal - media_regiao,2) as diferenca
from conta;



-- 4. O "Radar de Risco" (Subquery Correlacionada)
-- Identifique os cooperados que possuem contratos de crédito com status 'Em Atraso', mas que realizaram entregas de safra nos últimos 12 meses.
-- A cooperativa quer saber quem tem grão no silo, mas não está pagando as contas.

SELECT co.nome_produtor
FROM cooperado co
WHERE EXISTS (
    select 1 
    from contrato_credito ct 
    where ct.id_cooperado = co.id_cooperado
    and ct.status_contrato = 'Em Atraso'
)
and exists (
    select 1 
    from entrega_safra es
    where es.id_cooperado = co.id_cooperado
    and es.data_entrega >= date('now', '-12 months')
);



-- 5. Soma Acumulada de Entregas (Running Total)
-- Para fins de logística, os silos precisam prever seu preenchimento. Construa uma visão temporal que mostre a data da entrega, 
-- a quantidade de sacas entregues de milho no ano de 2023, e uma coluna com a soma acumulada de sacas recebidas até aquela data na cooperativa inteira.

with filtro as (
select es.data_entrega, SUM(es.quantidade) as qtdeentregue
from entrega_safra es
join cultura_agricola c on es.id_cultura = c.id_cultura
where es.data_entrega BETWEEN '2023-01-01' AND '2023-12-31'
and c.nome_cultura = 'Milho'
group by es.data_entrega
)
select *,
sum(qtdeentregue) over (order by data_entrega ) as acumulado
from filtro;



-- 6. Detecção de Outliers nas Entregas de Safra
-- O time de auditoria suspeita de fraudes nas notas fiscais. Identifique as entregas de safra cujo valor total (quantidade * valor unitário) seja maior que a média + 2 vezes 
-- o desvio padrão do valor total das entregas daquela cultura específica. (Dica: No SQLite, calcule o desvio padrão usando a fórmula da variância em uma CTE).

WITH valores AS (
    SELECT
        es.id_entrega,
        es.id_cultura,
        (es.quantidade * es.valor_unitario) AS valor_total
    FROM entrega_safra es
),
estatisticas AS (
    SELECT
        id_cultura,
        AVG(valor_total) AS media,
        AVG(valor_total * valor_total) - 
        (AVG(valor_total) * AVG(valor_total)) AS variancia
    FROM valores
    GROUP BY id_cultura
)
SELECT 
    v.id_entrega,
    v.id_cultura,
    v.valor_total
FROM valores v
JOIN estatisticas e
    ON v.id_cultura = e.id_cultura
WHERE v.valor_total > (e.media + 2 * SQRT(e.variancia));



-- 7. Média Móvel de Preços
-- O mercado agrícola é muito volátil. Calcule a média móvel do valor_unitario da soja considerando a entrega atual e as 2 entregas imediatamente 
-- anteriores a ela (ordenadas pela data de entrega).

select es.data_entrega,
round(avg(valor_unitario) over (
    ORDER BY data_entrega 
    ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
), 2) as media_movel
from entrega_safra es
join cultura_agricola ca on es.id_cultura = ca.id_cultura
where ca.nome_cultura = 'Soja' 
and es.data_entrega BETWEEN '2023-01-01' AND '2023-12-31';



-- 8. Receita YoY (Year-over-Year)
-- O CEO precisa saber se a cooperativa faturou mais com as entregas de Soja em 2024 comparado a 2023. 
-- Retorne o ano, o valor financeiro total (qtd * valor) da soja recebida naquele ano, e a porcentagem de crescimento ou queda em relação ao ano anterior.

with total2023 as (
select sum(es.quantidade * es.valor_unitario) AS valor_total23
from entrega_safra es
join cultura_agricola ca on es.id_cultura = ca.id_cultura
where es.data_entrega >= '2023-01-01' 
and es.data_entrega < '2024-01-01'
and ca.nome_cultura = 'Soja'
),
total2024 as (
select sum(es.quantidade * es.valor_unitario) AS valor_total24
from entrega_safra es
join cultura_agricola ca on es.id_cultura = ca.id_cultura
where es.data_entrega >= '2024-01-01' 
and es.data_entrega < '2025-01-01'
and ca.nome_cultura = 'Soja'
)
select *,
ROUND(
    (valor_total24 - valor_total23) / NULLIF(valor_total23, 0) * 100.00,
    2
) as crescimento
from total2023, total2024;



-- 9. Identificando Clientes "Diamante"
-- Quais são os cooperados que estão no quartil superior (top 25%) em termos de hectares de propriedade e que nunca tiveram uma parcela de crédito paga com atraso 
-- (data de pagamento > data de vencimento) ou não paga?

WITH diamante AS (
    SELECT 
        co.nome_produtor,
        co.tamanho_propriedade_ha,
        NTILE(4) OVER (
            ORDER BY co.tamanho_propriedade_ha DESC
        ) AS quartil
    FROM cooperado co
    WHERE NOT EXISTS (
        SELECT 1
        FROM contrato_credito cc
        JOIN parcela_credito pc 
            ON cc.id_contrato = pc.id_contrato
        WHERE cc.id_cooperado = co.id_cooperado
        AND (
            pc.data_pagamento > pc.data_vencimento
            OR pc.data_pagamento IS NULL
        )
    )
)
SELECT *
FROM diamante
WHERE quartil = 1;



-- 10. Days Sales Outstanding (DSO) - Comportamento de Pagamento
-- Qual é a média de dias de atraso dos pagamentos, agrupada por modalidade de crédito? Avalie apenas as parcelas onde a data_pagamento ocorreu após a data_vencimento.
-- Dificuldade: Intermediário

select 
AVG(pc.data_pagamento - pc.data_vencimento) AS media_dias_atraso
from contrato_credito cc
join parcela_credito pc on cc.id_contrato = pc.id_contrato
where pc.data_pagamento > pc.data_vencimento;