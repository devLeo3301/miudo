<div align="center">

# Miúdo

**Planejamento financeiro familiar simples, semanal e colaborativo.**

Organize contas, cartões, metas e renda da família em um só lugar, com cálculo automático do mês, suporte a renda variável e assistente via WhatsApp com IA.

![Versão](https://img.shields.io/badge/versão-1.2.8%2B25-3730A3?style=flat-square)
![Flutter](https://img.shields.io/badge/Flutter-Dart%20%5E3.13.5-02569B?style=flat-square&logo=flutter&logoColor=white)
![Firebase](https://img.shields.io/badge/Backend-Firebase%20%28Auth%20%2B%20Firestore%29-FFCA28?style=flat-square&logo=firebase&logoColor=black)
![Análise](https://img.shields.io/badge/flutter%20analyze-0%20issues-0F766E?style=flat-square)
![Testes](https://img.shields.io/badge/testes-13%2F13%20passando-0F766E?style=flat-square)

</div>

---

## Sobre o Projeto

O **Miúdo** é um aplicativo **Flutter** integrado ao **Firebase** criado para ajudar famílias a terem clareza real sobre o dinheiro ao longo do mês. Em vez de mostrar apenas um saldo solto ou uma planilha complexa, o app divide o planejamento em **semanas ativas**, calcula o que já está comprometido com contas e cartões, projeta quanto sobra de verdade e acompanha metas compartilhadas em tempo real.

Além do app mobile, o projeto conta com integração para **assistente via WhatsApp com IA** (via `whatsapp_bot/` na Vercel, `functions/` no Firebase e `evolution_docker/`), permitindo lembretes diários, sugestões e aplicação de planos direto pela conversa.

---

## Principais Funcionalidades

| Área | O que o usuário consegue fazer |
| :--- | :--- |
| **Home** | Visão rápida do mês com renda semanal/mensal, saldo livre e status do planejamento. |
| **Plano** | Divisão automática do mês em semanas ativas, suporte a renda fixa e variável (`variable_income_view.dart`), ajustes mensais (`monthly_override.dart`) e projeção de sobra. |
| **Contas** | Cadastro e controle de contas do mês, valores separados por semana e baixa de pagamentos que devolve o valor corretamente ao saldo livre. |
| **Cartões** | Gestão de faturas, cálculo de limite disponível, percentual de utilização e alerta de limite ultrapassado. |
| **Caixinhas** | Metas de economia compartilhadas com acompanhamento do quanto falta e estimativa de períodos para atingir o objetivo. |
| **Família** | Ambiente colaborativo com múltiplos membros, configuração inicial guiada e histórico de atividades (`family_activity.dart`). |
| **Assistente WhatsApp (IA)** | Endpoints serverless para receber mensagens, enviar lembretes diários, sugerir planos e aplicar alterações no Firestore usando **Groq**. |
| **Segurança e UX** | Login com e-mail e senha (`Firebase Auth`), bloqueio local/biométrico (`local_auth`), notificações locais, modo claro/escuro e tutorial guiado. |

### Motor de cálculo e indicadores financeiros

O domínio do app (`lib/utils/month_planner.dart`, `lib/utils/currency_utils.dart` e modelos em `lib/models/`) já calcula métricas prontas para consumo das telas e relatórios:

- **`healthStatus`**: classificação automática de saúde do plano (`healthy`, `attention`, `critical`).
- **`committedCents` e `commitmentRatio`**: total e percentual da renda já comprometidos.
- **`savingsRate`**: taxa de poupança considerando reservas e caixinhas.
- **`dailyFreeCents`**: média segura para gastar por dia no mês ou na semana.
- **`paidBillsCount`, `pendingBillsCount` e `upcomingPendingBills`**: acompanhamento granular de contas por semana.
- **`availableLimitCents`, `limitUtilization` e `isOverLimit`**: saúde dos cartões de crédito.
- **`remainingToGoalCents` e `estimatedPeriodsToGoal`**: projeção realista para concluir cada caixinha.

---

## Identidade Visual e Design System

O app adota a direção visual **Grão & Equilíbrio + Grafite & Índigo v2**, definida em `lib/theme/miudo_theme.dart` e `lib/widgets/miudo_logo.dart`.

- **Marca (`MiudoLogo`)**: símbolo vetorial *Grão & Equilíbrio* (duas cápsulas escalonadas + ponto de equilíbrio) dentro de um *squircle* adaptável aos temas claro e escuro, acompanhado da wordmark `Miúdo` em `Inter` `w700`.
- **Tipografia**: fonte `Inter` (via `google_fonts`) com **algarismos tabulares** (`FontFeature.tabularFigures()`) em valores monetários para alinhamento limpo de `R$`.
- **Raios (`MiudoRadii`)**: escala consistente (`8 / 14 / 20 / 999`) e cards planos com borda sutil de `1px`.

| Token | Tema Claro | Tema Escuro | Uso |
| :--- | :---: | :---: | :--- |
| **Primária** | `#3730A3` | `#A5B4FC` | Ações principais, destaques e navegação ativa |
| **Primária suave** | `#EEF2FF` | `#1E2240` | Fundos leves, badges e chips |
| **Fundo** | `#F7F8FA` | `#0B0D12` | Canvas principal do aplicativo |
| **Superfície / Card** | `#FFFFFF` | `#141821` | Cards e painéis |
| **Borda** | `#E6E8EE` | `#262D3D` | Divisores e contorno de `1px` |
| **Texto principal** | `#0F172A` | `#F4F6FA` | Títulos e valores principais |
| **Texto secundário** | `#475569` | `#94A3B8` | Legendas e informações de apoio |
| **Positivo** | `#0F766E` | `#5EEAD4` | Economia, contas pagas e metas no ritmo |

---

## Arquitetura do Projeto

```mermaid
flowchart LR
    U["Família (App Flutter)"] --> A["Firebase Auth"]
    U --> F["Cloud Firestore (southamerica-east1)"]
    U --> L["Notificações Locais & Biometria"]
    W["WhatsApp (Evolution API)"] --> B["Bot Serverless (Vercel / Cloud Functions)"]
    B --> G["IA (Groq)"]
    B --> F
```

### Estrutura de pastas

```text
miudo/
├── lib/
│   ├── main.dart                    # Inicialização do app e tema
│   ├── firebase_options.dart        # Configuração do Firebase
│   ├── models/                      # Modelos de domínio (contas, cartões, caixinhas, família, renda, etc.)
│   ├── screens/                     # Telas principais (Auth, Onboarding, FamilySetup, MainShell)
│   │   └── tabs/                    # Abas Home, Plano, Contas, Cartões, Caixinhas, Família e Renda Variável
│   ├── services/                    # Serviços (Firestore, snapshot do plano, IA, notificações, bloqueio, update)
│   ├── theme/                       # Paleta Grafite & Índigo v2 e controlador de tema
│   ├── utils/                       # Motor de cálculo mensal/semanal, moeda, calendário e avatar
│   └── widgets/                     # Logo vetorial, avatares, tutorial guiado e componentes comuns
├── test/
│   ├── month_planner_test.dart      # Testes unitários do planejador mensal e cálculos
│   └── widget_test.dart             # Teste de widget com loader em memória
├── functions/                       # Firebase Cloud Functions (Node.js 20 + Firebase Admin)
├── whatsapp_bot/                    # Funções serverless (Vercel) para webhook, lembretes e planos via IA
├── evolution_docker/                # Docker Compose para Evolution API (integração WhatsApp)
├── tool/
│   └── generate_brand_icons.dart    # Utilitário para geração de ícones da marca
├── assets/                          # Recursos visuais auxiliares
├── releases/                        # APKs compilados para distribuição (hosting Firebase)
├── firebase.json                    # Configuração de Auth, Firestore, Hosting e Functions
└── firestore.rules                  # Regras de segurança do Firestore
```

---

## Stack Tecnológica

| Camada | Tecnologias |
| :--- | :--- |
| **App Mobile / UI** | Flutter, Dart `^3.13.5`, Material Design, `google_fonts` (`Inter`), `cupertino_icons` |
| **Backend e Dados** | Firebase Core, Firebase Auth (e-mail/senha), Cloud Firestore (`southamerica-east1`) |
| **Recursos Nativos** | `local_auth`, `flutter_local_notifications`, `timezone`, `image_picker`, `image`, `shared_preferences`, `url_launcher` |
| **Automação e IA** | Node.js 20, `firebase-admin`, `firebase-functions`, Vercel Serverless Functions (`whatsapp_bot/`), Groq, Evolution API (Docker) |
| **Qualidade** | `flutter_lints`, `flutter_test` |

---

## Como Executar Localmente

### Pré-requisitos

- **Flutter SDK** compatível com **Dart `^3.13.5`**
- Um projeto **Firebase** configurado com Authentication (E-mail/Senha) e Cloud Firestore
- **Android Studio** ou emulador/dispositivo físico para rodar o app
- **Node.js 20+** *(opcional, apenas para rodar ou publicar `functions/` e `whatsapp_bot/`)*

### 1. Instalar dependências e executar o app

```bash
flutter pub get
flutter run
```

### 2. Validar código e testes

```bash
flutter analyze --no-fatal-infos
flutter test
```

### 3. Gerar APK de release (Android)

```bash
flutter build apk --release
```

### 4. Serviços auxiliares *(opcional)*

- **Firebase Cloud Functions (`functions/`)**: instale as dependências com `npm install` dentro de `functions/` e publique com a CLI do Firebase.
- **Bot de WhatsApp (`whatsapp_bot/`)**: configure as variáveis de ambiente do projeto (credenciais do Firebase Admin e chave da API Groq) diretamente no painel da Vercel antes de fazer o deploy.
- **Evolution API (`evolution_docker/`)**: utilize o `docker-compose.yml` para subir o gateway de WhatsApp localmente ou em servidor próprio.

> **Segurança:** nunca versionar chaves privadas, tokens de API ou arquivos `.env` com credenciais reais.

---

## Status Atual e Qualidade

Última validação registrada na versão **`1.2.8+25`**:

| Verificação | Resultado |
| :--- | :--- |
| `flutter analyze --no-fatal-infos` | **0 problemas** (`No issues found`) |
| `test/month_planner_test.dart` | **12/12 passando** |
| `test/widget_test.dart` | **1/1 passando** |
| Build Android | `releases/miudo-1.2.8.apk` gerado |

---

## Próximos Passos

- **Conectar as novas métricas na UI**: exibir `healthStatus`, `dailyFreeCents`, `commitmentRatio`, `savingsRate`, `limitUtilization` e `estimatedPeriodsToGoal` diretamente nas abas principais.
- **Modularização das telas maiores**: dividir gradualmente `month_tab.dart`, `cards_tab.dart`, `bills_tab.dart` e `onboarding_screen.dart` em subwidgets menores.
- **Ativos e identidade nativa**: definir o uso final de `assets/miudo_assistente_avatar.jpg` e `assets/miudo_logo.png`, além de configurar ícone nativo e *splash screen* para Android/iOS.
- **Validação em dispositivo real**: testes visuais, contraste e acessibilidade (leitores de tela) em aparelho físico com a nova identidade **Grão & Equilíbrio**.

---

<div align="center">
  <sub>Projeto <strong>Miúdo</strong> · Feito para tornar o planejamento financeiro da família mais leve e previsível.</sub>
</div>