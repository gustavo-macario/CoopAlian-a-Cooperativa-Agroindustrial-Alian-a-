# 🌾 Análise de Dados Agroindustriais - CoopAliança

## 📌 Sobre o Projeto
Este repositório contém a modelagem e análise de dados da **CoopAliança**, uma cooperativa agroindustrial fictícia. O objetivo deste projeto é aplicar conceitos de SQL para resolver problemas reais de negócio no setor do agronegócio e crédito rural.

## 🗄️ Modelagem do Banco de Dados (Diagrama ER)

Abaixo está o diagrama de entidade-relacionamento das 6 tabelas principais que suportam a operação de crédito e recebimento de grãos da cooperativa:

    REGIAO {
        int id_regiao PK
        string nome_regiao
        string estado
    }
    COOPERADO {
        int id_cooperado PK
        string nome_produtor
        int id_regiao FK
        float tamanho_propriedade_ha
        string perfil_produtor
        date data_filiacao
    }
    CULTURA_AGRICOLA {
        int id_cultura PK
        string nome_cultura
        string unidade_medida
    }
    ENTREGA_SAFRA {
        int id_entrega PK
        int id_cooperado FK
        int id_cultura FK
        date data_entrega
        decimal quantidade
        decimal valor_unitario
        string classificacao_qualidade
    }
    CONTRATO_CREDITO {
        int id_contrato PK
        int id_cooperado FK
        string modalidade
        date data_contratacao
        decimal valor_principal
        decimal taxa_juros_anual
        string status_contrato
    }
    PARCELA_CREDITO {
        int id_parcela PK
        int id_contrato FK
        int numero_parcela
        date data_vencimento
        decimal valor_parcela
        date data_pagamento
        decimal valor_pago
    }
