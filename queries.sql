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

-- 11. Comparativo de Performance por Hectare
-- A área técnica agronômica quer avaliar a eficiência. Calcule a proporção de "Sacas Entregues por Hectare" para cada cooperado na cultura de Soja em 2024. 
-- Liste apenas os cooperados cuja proporção é superior à média global da cooperativa.

with media_por_cooperado as (
select co.nome_produtor,
round(sum(es.quantidade) / co.tamanho_propriedade_ha,2) as media_cooperado
 from cooperado co

join ENTREGA_SAFRA es on co.id_cooperado = es.id_cooperado
join CULTURA_AGRICOLA ca on es.id_cultura = ca.id_cultura

where data_entrega between '2024-01-01' and '2024-12-31'
and ca.nome_cultura = 'Soja'

group by co.nome_produtor, co.id_cooperado, co.tamanho_propriedade_ha
),

media_total as (
select media_cooperado, nome_produtor,
avg(media_cooperado) over() as media_total
 from media_por_cooperado
)

select nome_produtor, media_cooperado from media_total
where media_cooperado > media_total;

-- 12. Histórico de Inadimplência Recorrente
-- Usando uma CTE, encontre os produtores que possuem mais de 1 contrato registrado e, em todos os seus contratos, existe pelo menos uma parcela não paga ou paga com atraso.


with contratos_problematicos as (
select co.id_cooperado, co.nome_produtor, count(distinct cc.id_contrato) as conta from cooperado co

join CONTRATO_CREDITO cc on co.id_cooperado = cc.id_cooperado
join PARCELA_CREDITO pc on cc.id_contrato = pc.id_contrato

    where pc.data_pagamento is null or pc.data_pagamento > pc.data_vencimento

group by co.id_cooperado, co.nome_produtor
),

total_contratos as (
select co.id_cooperado, co.nome_produtor, count(distinct cc.id_contrato) as conta from cooperado co

join CONTRATO_CREDITO cc on co.id_cooperado = cc.id_cooperado

group by co.id_cooperado, co.nome_produtor
)

select t.nome_produtor
from total_contratos t
join contratos_problematicos p
   on t.id_cooperado = p.id_cooperado
where
   t.conta > 1
   and t.conta = p.conta;

-- 13. Densidade de Entregas 
-- A cooperativa lançou um programa de fidelidade. Liste todos os cooperados que entregaram Trigo,
--  criando um ranking baseado no valor unitário mais alto conseguido na venda do grão. 
--  Se dois produtores conseguiram o mesmo preço, eles devem empatar no ranking e o próximo número da sequência não pode ser pulado.

with maximo_coo as (
select co.id_cooperado,
co.nome_produtor,
max(es.valor_unitario) as maximo from cooperado co

join entrega_safra es on co.id_cooperado = es.id_cooperado
join CULTURA_AGRICOLA ca on es.id_cultura = ca.id_cultura

where ca.nome_cultura = 'Trigo'

group by co.id_cooperado, co.nome_produtor
)

select nome_produtor,
dense_rank() over (order by maximo desc) as ranking
 from maximo_coo;


-- 14. Análise de Faturamento vs Comprometimento
-- Crie um indicador de saúde financeira: para cada cooperado, divida o valor financeiro total de suas entregas (todas as culturas)
--  pelo valor principal total de seus contratos de crédito ativos. Liste do mais saudável ao menos saudável. 
--  Produtores sem crédito devem aparecer com o indicador nulo ou máximo.


with total_co as (
select co.id_cooperado,
co.nome_produtor,
sum(es.valor_unitario * es.quantidade) as total from cooperado co

left join entrega_safra es on co.id_cooperado = es.id_cooperado

group by co.id_cooperado, co.nome_produtor
),

calculo as (
select co.id_cooperado, co.nome_produtor,
round(total / nullif(sum(cc.valor_principal), 0),2 ) as conta
 from total_co co

left join CONTRATO_CREDITO cc on co.id_cooperado = cc.id_cooperado
and cc.status_contrato = 'Ativo'

group by co.id_cooperado, co.nome_produtor, co.total
)

select * from calculo
order by conta desc nulls last;

-- 15. A Matriz de Qualidade (Pivotização simulada)
-- A diretoria comercial precisa de um resumo. Gere um relatório mostrando cada região e o volume total (quantidade) de sacas entregues, dividido em três colunas distintas de classificação de qualidade: Volume_A, Volume_B e Volume_C.

select r.nome_regiao,
sum(case when classificacao_qualidade = 'A' then es.quantidade else 0 end) as Volume_A,
sum(case when classificacao_qualidade = 'B' then es.quantidade else 0 end) as Volume_B,
sum(case when classificacao_qualidade = 'C' then es.quantidade else 0 end) as Volume_C
from regiao r
join cooperado co on r.id_regiao = co.id_regiao
join entrega_safra es on co.id_cooperado = es.id_cooperado
group by r.id_regiao, r.nome_regiao;


-- 16. Mediana de Valores de Crédito
-- A média é facilmente distorcida por grandes produtores. Calcule o valor mediano do valor_principal dos contratos de crédito por perfil_produtor. 

with ranqueando as (
    select co.perfil_produtor,
    cc.valor_principal,
    row_number() over (PARTITION BY co.perfil_produtor order by cc.valor_principal) as rn,
    count(cc.valor_principal) over (PARTITION BY co.perfil_produtor) as total_linha
    from cooperado co
    join contrato_credito cc on co.id_cooperado = cc.id_cooperado
)
select perfil_produtor, avg(valor_principal) as mediana
from ranqueando
where rn in ((total_linha + 1) /2, (total_linha + 2) / 2)
group by perfil_produtor;


-- 17. O "Efeito Tesoura" 
-- O analista financeiro quer descobrir o tempo que os cooperados levam para voltar a tomar crédito após quitarem uma dívida. Descubra a diferença em dias entre a data de contratação de um novo empréstimo e a contratação do empréstimo anterior do mesmo cooperado.

with datas_contratos as (
    select *,
    lag(cc.data_contratacao) over (PARTITION BY co.id_cooperado order by cc.data_contratacao) as datas
    from cooperado co
    join CONTRATO_CREDITO cc on co.id_cooperado = cc.id_cooperado
)
select *,
       julianday(data_contratacao) - julianday(datas) as diferenca_dias
from datas_contratos;


-- 18. Distribuição Percentual da Safra
-- Do total financeiro movimentado por entregas de safra em uma determinada região, qual a porcentagem exata que o cooperado "Fazenda Boa Vista" representa para sua região?

select r.nome_regiao,
sum(case when co.nome_produtor = 'Fazenda Boa Vista' then (es.valor_unitario * es.quantidade) else 0 end) * 100.00
/
nullif(sum(es.quantidade * es.valor_unitario), 0) as percentual
from entrega_safra es 
join cooperado co on es.id_cooperado = co.id_cooperado
join regiao r on co.id_regiao = r.id_regiao
group by r.nome_regiao;


-- 19. Conciliação de Valores (Anomalias)
-- A auditoria pediu os dados: liste as parcelas em que o valor_pago foi superior em mais de 5% ao valor_parcela estipulado, exibindo o número do contrato, a diferença em reais e a quantidade de dias de atraso que justificariam esse aumento.

select pc.id_contrato,
pc.valor_pago - pc.valor_parcela as dif_reais,
julianday(pc.data_pagamento) - julianday(pc.data_vencimento) as dias_atrasos
from PARCELA_CREDITO pc
where pc.valor_pago > pc.valor_parcela * 1.05;

-- 20. O Sumário do Executivo (A Grande Consulta)
-- Faça uma query que consolide: o nome do cooperado, sua região, o número total de entregas realizadas, o volume financeiro total gerado por ele, e o total de dívidas ativas. Apenas para cooperados que geraram um volume financeiro no top 10% da cooperativa inteira.

with ranqueando as (
    select 
        co.id_cooperado, 
        co.nome_produtor, 
        r.nome_regiao,
        count(es.id_entrega) as qtde_entregas,
        sum(es.quantidade * es.valor_unitario) as total_gerado,
        percent_rank() over (order by sum(es.quantidade * es.valor_unitario)) as percentil
    from cooperado co 
    join regiao r on co.id_regiao = r.id_regiao
    join entrega_safra es on co.id_cooperado = es.id_cooperado 
    group by co.id_cooperado, co.nome_produtor, r.nome_regiao
),
dividas as (
    select 
        cc.id_cooperado,
        coalesce(sum(pc.valor_parcela), 0) as total_dividas
    from contrato_credito cc
    left join parcela_credito pc on cc.id_contrato = pc.id_contrato
    where cc.status_contrato = 'Ativo'
    group by cc.id_cooperado
)
select 
    r.nome_produtor,
    r.nome_regiao,
    r.qtde_entregas,
    r.total_gerado,
    coalesce(d.total_dividas, 0) as total_dividas_ativas
from ranqueando r
left join dividas d on r.id_cooperado = d.id_cooperado
where r.percentil >= 0.9;
