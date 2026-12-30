<div align="center">

# Miúdo

**Planejamento financeiro familiar simples, semanal e colaborativo.**

Organize contas, cartões, objetivos, carteira e gastos da família em um só lugar, com cálculo semanal automático, projeção para os próximos meses e o **Miu**, assistente financeiro com IA.

![Versão](https://img.shields.io/badge/versão-1.3.1%2B28-7C3AED?style=flat-square)
![Flutter](https://img.shields.io/badge/Flutter-Dart%20%5E3.13.5-02569B?style=flat-square&logo=flutter&logoColor=white)
![Firebase](https://img.shields.io/badge/Backend-Firebase%20%28Auth%20%2B%20Firestore%29-FFCA28?style=flat-square&logo=firebase&logoColor=black)
![Análise](https://img.shields.io/badge/flutter%20analyze-0%20issues-059669?style=flat-square)
![Testes unitários](https://img.shields.io/badge/testes%20unitários-41%2F41%20passando-059669?style=flat-square)

</div>

---

## Sobre o Projeto

O **Miúdo** é um aplicativo **Flutter** integrado ao **Firebase** criado para dar clareza real sobre o dinheiro da família ao longo do mês. Em vez de uma planilha pesada ou de um saldo solto, o app organiza o mês em **semanas ativas**, mostra o que já está comprometido com contas e cartões, projeta a sobra real e acompanha caixinhas e objetivos compartilhados em tempo real.

Além do aplicativo mobile, o projeto mantém endpoints serverless em `whatsapp_bot/` (hospedados na Vercel) para o assistente **Miu** dentro do app (via **Gemini**), além de estrutura auxiliar para lembretes diários e integração opcional com WhatsApp (`functions/` e `evolution_docker/`).

---

## Novidades da Série 1.3

- **Versão `1.3.1+28` (`releases/miudo-1.3.1.apk`, 63,8 MB):** build de release atualizado com todas as melhorias abaixo.
- **Ciclo semanal mais fiel:** separa valores por semana, agenda o pagamento na semana em que a caixinha completa 100% (antes do vencimento real `Venc. dd/MM`) e inicia a reserva do próximo mês após o pagamento, com rótulo explícito (`Próx. mês (Fev)`, `Próx. mês (Jan)`, etc.).
- **Simulador de Objetivos (`GoalPlanner`):** prazo por **quantidade de meses (1 a 120)** ou **data alvo** (ex.: casamento em `14/12/2027`), escolha de **quando começar a juntar** (`goalStartDate`), uso da média das contas variáveis não confirmadas e sugestões automáticas de datas/valores quando não cabe no prazo.
- **Carteira com registro de gastos:** a antiga aba **Caixinhas** virou **Carteira**, mantendo todas as caixinhas e ganhando uma visão mensal de **Gastos** por categoria, por caixinha e histórico completo.
- **Novo visual da tela de Cartões:** interface atualizada para a identidade **Noite Violeta**, com carrossel de cartões, atalhos rápidos, barras de limite/caixinha e projeção futura corrigida (apenas assinaturas recorrentes e parcelas ativas).
- **Assistente Miu (no app):** renomeado de Tico para **Miu**, conectado ao endpoint `/api/bot_message` na Vercel usando **Gemini** com contexto seguro da família via Firebase Admin SDK.

---

## Principais Funcionalidades

| Área | O que o usuário consegue fazer |
| :--- | :--- |
| **Início** | Resumo do mês no visual **Noite Violeta**, atalhos rápidos, visão de saldo livre, acesso à Carteira e entrada para o **Miu**. |
| **Plano** | Divisão automática do mês em semanas ativas, renda fixa e variável (`variable_income_view.dart`), ajustes mensais (`monthly_override.dart`), confirmação de valores do mês (`month_confirmation_sheet.dart`) e acompanhamento de separações e pagamentos por semana. |
| **Contas e Objetivos** | Cadastro de contas fixas, variáveis e parceladas com barras de progresso das caixinhas, baixa de pagamento no mês correto do vencimento e simulador de objetivos com prazo em meses, data alvo e data de início. |
| **Cartões** | Gestão de faturas por mês, limite disponível, percentual usado, alerta de limite excedido, caixinha do cartão, compras à vista/parceladas e assinaturas recorrentes. |
| **Carteira** | Duas visões na mesma aba: **Caixinhas** (reservas, objetivos, adições, ajuste de saldo e baixas) e **Gastos** (total mensal, ranking por categoria, divisão por caixinha e histórico detalhado). |
| **Família** | Ambiente colaborativo com múltiplos membros, convites (`family_invites`), divisão de contas e registro de atividades (`family_activity.dart`). |
| **Miu (Assistente IA)** | Conversa dentro do app (`ai_chat_screen.dart` e `ai_tickets_screen.dart`) integrada ao endpoint serverless `/api/bot_message` (Gemini) com fallback offline quando sem conexão. |
| **Segurança e UX** | Login com e-mail e senha (`Firebase Auth`), bloqueio biométrico/local (`local_auth`), notificações locais, temas claro e escuro, verificação de atualização via GitHub Releases (`app_update_service.dart`) e tutorial guiado. |

### Categorias de gastos na Carteira (`ExpenseCategory`)

`Saúde / Remédios`, `Mercado`, `Alimentação`, `Transporte`, `Casa / Conserto`, `Imprevisto`, `Lazer` e `Outros` (compatível com registros antigos gravados em `box_expenses`).

---

## Regras de Negócio e Planejamento

Estas diretrizes orientam o motor de cálculo e a evolução do produto:

- **Ciclo de pagamento semanal (`MonthPlanner`):** durante as semanas o app separa valores na caixinha; na semana em que a caixinha completa 100% da conta (respeitando o vencimento real com `dueYear`/`dueMonth`), exibe o pagamento antes do vencimento; só depois passa a considerar a reserva do próximo mês.
- **Saldo cheio da caixinha:** o planejamento sempre olha o valor **completo** da caixinha da família para saber o que falta ou está pronto. A divisão configurada na família entra apenas nos valores de separação de cada membro.
- **Transição de mês (confirmado vs. média):** contas variáveis confirmadas usam o valor do mês (`monthly_overrides/{YYYY-MM}` / `monthlyAmounts`); para simulações e meses ainda não confirmados, o app usa a média histórica via `Bill.averageVariableAmountCents(maxMonths: 6)`.
- **Contas pós-pagas e rótulos claros:** o planejamento exibe `Venc. dd/MM` para diferenciar vencimentos na virada do mês (ex.: `01/12` vs. `01/01`) e qual mês está sendo reservado em cada separação (`Próx. mês (Fev)`).
- **Objetivos com prazo flexível (`GoalPlanner`):** suportam prazo em meses (`1..120`), data alvo específica (`goalTargetDate`) e data de início (`goalStartDate`). Antes do mês de início, o objetivo não entra no plano mensal. Quando inviável no prazo, o app calcula alternativas de data e valor mensal/semanal.
- **Previsão de cartão de crédito (`CreditCard`):** compras à vista e a fatura corrente não se repetem nos meses seguintes. Apenas assinaturas recorrentes e parcelas ainda ativas (`currentInstallment < installments`) entram na projeção futura (`recurringNextMonthCents` e `advanceOneMonth()`).
- **Pagamentos e abate automático:** marcar uma conta como paga abate o valor correspondente da caixinha no mês real do vencimento, preservando a consistência do planejamento.

---

## Identidade Visual e Design System

O app adota a direção visual **Noite Violeta** (*dark-first*), definida em `lib/theme/miudo_theme.dart`, mantendo o símbolo vetorial **Grão & Equilíbrio** (`lib/widgets/miudo_logo.dart`).

- **Marca (`MiudoLogo`):** símbolo vetorial *Grão & Equilíbrio* em `MiudoLogo` adaptado à paleta Noite Violeta.
- **Tipografia:** fonte `Inter` (via `google_fonts`) com **algarismos tabulares** para alinhamento limpo de valores em `R$`.
- **Raios (`MiudoRadii`):** `sm: 10`, `md: 16`, `lg: 22`, `pill: 999`.
- **Assets ativos em `pubspec.yaml`:** `assets/hero_wallet.png` e `assets/miudo_assistant.png`.

| Token | Tema Claro | Tema Escuro | Uso |
| :--- | :---: | :---: | :--- |
| **Primária** | `#7C3AED` | `#7C3AED` | Ações principais e destaques |
| **Destaque / Brilho** | `#7C3AED` | `#C4B5FD` / `#8B5CF6` | Ícones, chips e brilhos suaves |
| **Fundo** | `#F6F5FA` | `#090611` | Canvas principal do aplicativo |
| **Card** | `#FFFFFF` | `#151024` | Cards e painéis |
| **Input** | `#EFECF7` | `#1E1733` | Campos e superfícies internas |
| **Borda** | `#E3DDF0` | `#2E234D` | Divisores e contornos finos |
| **Positivo** | `#059669` | `#34D399` (bg `#0C2E26`) | Sobra, metas batidas e contas pagas |
| **Contas / Azul** | `#3B82F6` | `#3B82F6` | Indicadores de contas e parcelas |
| **Aviso** | `#B45309` | `#F59E0B` | Atenção e prazos apertados |
| **Perigo** | `#BE123C` | `#FB7185` | Limite excedido e erros |
| **Texto primário** | `#18112B` | `#F8F7FC` | Títulos e valores principais |
| **Texto secundário** | `#5B5273` | `#A69EC0` | Legendas e apoio |

---

## Arquitetura

```mermaid
flowchart LR
    U["Família (App Flutter)"] --> A["Firebase Auth"]
    U --> F["Cloud Firestore (southamerica-east1)"]
    U --> L["Notificações Locais & Biometria"]
    U --> M["API Miu (/api/bot_message na Vercel)"]
    M --> GM["Gemini API"]
    M --> F
    W["WhatsApp opcional (Evolution API)"] --> B["Endpoints Legados (Vercel / Functions)"]
    B --> GQ["Groq / Gemini"]
    B --> F
```

### Estrutura de pastas

```text
miudo/
├── lib/
│   ├── main.dart                    # Inicialização do app, Firebase e tema
│   ├── firebase_options.dart        # Configuração do Firebase
│   ├── models/                      # bill, box_expense, credit_card, family, monthly_override, saving_box, ai_ticket, etc.
│   ├── screens/                     # auth, onboarding, family_setup, main_shell, settings
│   │   ├── ai_chat/                 # Chat com o Miu e histórico de tickets
│   │   └── tabs/                    # Início, Plano, Contas, Cartões, Carteira (boxes_tab), Família e Renda Variável
│   ├── services/                    # planning, plan_snapshot, auth_family, ai_chat, notifications, app_lock, app_update
│   ├── theme/                       # Paleta Noite Violeta e controlador de tema
│   ├── utils/                       # month_planner, goal_planner, currency_utils, week_calendar, avatar_helper
│   └── widgets/                     # MiudoLogo, backdrop, avatares, tutorial guiado, month_confirmation_sheet
├── test/
│   ├── ai_chat_test.dart            # Testes do chat com o Miu
│   ├── box_expense_test.dart        # Testes de categorias e gastos da Carteira
│   ├── goal_planner_test.dart       # Testes de viabilidade de objetivos
│   ├── month_planner_test.dart      # Testes do planejador semanal/mensal e cartões
│   └── widget_test.dart             # Teste de fluxo completo com menu inferior
├── whatsapp_bot/api/                # Serverless Vercel (bot_message, bot_close, suggest_plans, apply_plan, daily_reminders, etc.)
├── functions/                       # Firebase Cloud Functions (Node.js 20 + firebase-admin)
├── evolution_docker/                # Docker Compose opcional para Evolution API (WhatsApp)
├── tool/
│   └── generate_brand_icons.dart    # Utilitário para geração de ícones da marca
├── assets/                          # hero_wallet.png, miudo_assistant.png e arquivos de apoio não incluídos no build
├── releases/                        # APKs compilados (ex.: miudo-1.3.1.apk, também configurado como public no Hosting)
├── firebase.json                    # Configuração de Auth, Firestore, Hosting e Functions
└── firestore.rules                  # Regras de segurança do Firestore
```

### Coleções principais no Firestore

`users`, `devices`, `families` (com subcoleções `members`, `bills`, `boxes`, `box_expenses`, `cards`, `incomes`, `activities`, `plan_deposits`, `plan_snapshots`, `monthly_overrides`, `ai_tickets`, `messages`), `family_invites` e `app_config/android_release`.

---

## Stack Tecnológica

| Camada | Tecnologias |
| :--- | :--- |
| **App Mobile / UI** | Flutter, Dart `^3.13.5`, Material Design, `google_fonts` (`Inter`), `cupertino_icons` |
| **Backend e Dados** | `firebase_core`, `firebase_auth` (e-mail/senha), `cloud_firestore` (`southamerica-east1`) |
| **Recursos Nativos** | `local_auth`, `flutter_local_notifications`, `timezone`, `image_picker`, `image`, `shared_preferences`, `url_launcher` |
| **IA e Serverless** | Node.js 20, `firebase-admin ^13.0.0`, `firebase-functions ^6.0.0`, Vercel Serverless Functions (`whatsapp_bot/`), **Gemini** (chat Miu), **Groq** (endpoints legados), Evolution API (Docker opcional) |
| **Qualidade** | `flutter_lints ^6.0.0`, `flutter_test` |

---

## Como Executar Localmente

### Pré-requisitos

- **Flutter SDK** compatível com **Dart `^3.13.5`**
- Projeto **Firebase** com Authentication (E-mail/Senha) e Cloud Firestore
- **Android Studio** ou dispositivo físico Android
- **Node.js 20+** *(opcional, para `functions/` e `whatsapp_bot/`)*

### 1. Instalar dependências e rodar o app

```bash
flutter pub get
flutter run
```

### 2. Validar análise estática e testes

```bash
flutter analyze --no-fatal-infos
flutter test
```

### 3. Gerar APK de release (Android)

Ao publicar uma nova versão, atualize juntos `version:` em `pubspec.yaml` e `kAppVersion` / `kAppBuildNumber` em `lib/services/app_update_service.dart`.

```bash
flutter build apk --release
```

O arquivo gerado em `build/app/outputs/flutter-apk/app-release.apk` pode ser copiado para `releases/miudo-<versao>.apk` (padrão atual: `releases/miudo-1.3.1.apk`).

### 4. Regras do Firestore e serviços auxiliares

- **Regras do Firestore:** publique `firestore.rules` após alterações de schema/limites:
  ```bash
  firebase deploy --only firestore:rules
  ```
- **Assistente Miu (`whatsapp_bot/`):** configure `GEMINI_API_KEY`, `FIREBASE_SERVICE_ACCOUNT_JSON` e (opcional) `GEMINI_MODEL` diretamente nas variáveis de ambiente da Vercel antes do deploy.
- **Cloud Functions (`functions/`):** rode `npm install` em `functions/` e publique pela CLI do Firebase se utilizar gatilhos no Firebase.
- **Evolution API (`evolution_docker/`):** opcional, apenas para gateway WhatsApp próprio.

> **Segurança:** nunca versione arquivos `.env`, `GEMINI_API_KEY`, tokens ou chaves de conta de serviço. Nunca embuta segredos de IA no APK.

---

## Status Atual e Qualidade

Última verificação executada em **`30/12/2026`** na versão **`1.3.1+28`**:

| Verificação | Resultado |
| :--- | :--- |
| `flutter analyze --no-fatal-infos` | **0 problemas** (`No issues found`, 80,5s) |
| Testes unitários (`ai_chat`, `box_expense`, `goal_planner`, `month_planner`) | **41/41 passando** |
| `test/widget_test.dart` | **1 falha conhecida:** ainda busca o rótulo antigo `"Caixinhas"` na `NavigationBar` (renomeado para `"Carteira"` na linha 941) |
| Build Android (`releases/miudo-1.3.1.apk`) | **Gerado** (`63,8 MB`, `29/12/2026`) |

---

## Planejamento e Próximos Passos

### Prioridade alta (antes do uso contínuo da `1.3.1`)
- **Publicar `firestore.rules` no Firebase:** liberar `goalMonths` até `120` e os campos opcionais `goalTargetDate` e `goalStartDate` em produção.
- **Atualizar `test/widget_test.dart`:** trocar `"Caixinhas"` por `"Carteira"` na verificação da barra inferior para zerar a suíte de testes.
- **Validar `releases/miudo-1.3.1.apk` em Android físico:** conferir planejamento semanal, objetivos com prazo/data de início, Cartões (temas claro e escuro) e Carteira (registro de gastos).

### Qualidade e evolução do produto
- **Testes adicionais de domínio:** cobrir especificamente `Bill.averageVariableAmountCents` e `MonthlyOverride.applyToBills`.
- **Assistente Miu e backend Vercel:** alinhar timeouts entre app e `/api/bot_message`, exibir erro com opção de tentar novamente, restringir CORS em `bot_message.js`, confirmar modelo Gemini em produção e revisar se `functions/ai_chat.js` pode ser arquivado.
- **Rótulos de divisão na aba Plano:** deixar ainda mais evidente quando o valor exibido é a parte individual do membro versus o total da família.
- **Identidade nativa e limpeza de assets:** gerar ícones de launcher definitivos do Miúdo (substituindo o ícone antigo) e remover arquivos de imagem não utilizados em `assets/`.
- **Modularização gradual:** quebrar telas extensas (`month_tab.dart`, `bills_tab.dart`, `cards_tab.dart`, `boxes_tab.dart`, `onboarding_screen.dart`) em subwidgets menores quando houver manutenção.
- **Revisão de WhatsApp/Evolution (se reativado):** corrigir riscos de configuração no `evolution_docker/docker-compose.yml` (`SERVER_URL`, banco/Redis e chave fixa).

---

<div align="center">
  <sub>Projeto <strong>Miúdo</strong> · Feito para tornar o planejamento financeiro da família mais leve e previsível.</sub>
</div>