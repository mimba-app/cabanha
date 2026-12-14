# Mimba: estado atual (checkpoint 2026-10-23)

> **Leia este arquivo primeiro.** É o ponto de partida de qualquer sessão nova no projeto. Consolida o que foi feito, o que está no ar, o que está pendente e o que estava sendo trabalhado, reunindo o conteúdo de 11 sessões do Claude Code (jul a out/2026) que não estava no repositório.
> O `HANDOFF.md` virou **histórico detalhado por frente** (várias seções dele estão desatualizadas, cada uma avisa quando é o caso). Quando este arquivo e o HANDOFF discordarem, este vence. O `CLAUDE.md` continua sendo a constituição técnica do projeto.
> **Não contém segredos.** Senhas, keys e tokens vivem no Supabase, no App Store Connect, no gerenciador de senhas do Pedro e em `mobile/android/keystore.properties` (gitignored).
> Limitação desta consolidação: o MCP do Supabase disponível na sessão que escreveu isto não tinha acesso ao projeto do Mimba, então números de banco (clientes, leads, assinaturas) **não foram reverificados em 23/10**. Os itens marcados "a confirmar" dependem de checagem ao vivo.

---

## 1. O que é o Mimba

SaaS multi-tenant de gestão de cabanhas de Cavalo Crioulo, integrado à ABCCC (Associação Brasileira de Criadores de Cavalo Crioulo). Marca: Mimba (razão social Mimba Tech), posicionamento "Gestão Crioulos".

- **Pessoas:** Pedro Portella (dono da plataforma, tech lead, suporte técnico direto), Luciano Mantelli (sócio, usuário-chave: cabanha Mãe de Deus, quem mais testa e reporta bugs) e Thiago Andreolla Persici (sócio/parceiro técnico do meio Crioulo, admin da Cabanha Santa Adelina). Os três estão na tabela `staff_mimba`.
- **Domínios:** `mimba.com.br` (landing, repo `mimba-app/mimba-landing`) e `app.mimba.com.br` (sistema, este repo `mimba-app/cabanha`).
- **Supabase:** projeto de produção `fmjfvfufkqswweyasjyp`. Projeto analítico separado "Mimba Lab" / `mimba-analytics`: `njynlsugmvtuvcczmuld` (ver ADR 0010).
- **Lançamento web:** oficial em 28/08/2026.

## 2. Linha do tempo resumida

| Quando | Marco |
|---|---|
| jul/2026 | Login identity-first, provisionamento por clone do template, convite de usuário (ciclo de 7 versões), segregação staging/produção, Reprodução Equina v2 e v3 |
| 02/08 | Incidente do rename `coberturas` (login quebrado, resolvido em minutos); meta V1.5 definida |
| 12 a 21/08 | Incidente das gestações "sumidas" (Mãe de Deus); redesign visual; `staging` promovida para `main` (21/08); Nutrição refatorada |
| 19/08 | Incidente da Área de Dados: carga de 83 mil linhas no projeto de produção derrubou as cabanhas. Origem do ADR 0010 e do projeto separado Mimba Lab |
| 21 a 23/08 | Empacotamento mobile Fase 1 (Capacitor iOS e Android), ícone e splash, assinatura do Android |
| 23/08 | Agente de IA v1 no ar (ADR 0006 e 0007) |
| 24 a 26/08 | Tela de Conta, Meu Perfil (`preferencias_usuario`, ADR 0008), política de privacidade, correções da Análise de Sangues, mapa genealógico |
| 26 a 28/08 | Agente com especialista ABCCC (ADR 0009, sincronização do Lab), novo modelo de preços, onboarding de novas cabanhas, captação de leads |
| 28/08 | **Lançamento oficial web** |
| 29/08 | Correções pós-lançamento (logout, garanhões duplicados, consanguinidade), limite real de animais e usuários por plano, admin de leads |
| 29/08 a 14/09 | Cabanha de demonstração para a Expointer, lojas (Play Console e App Store), respostas à revisão da Apple |
| 13/09 | **App iOS aprovado pela Apple** (versão 1.0, build 4) |
| 01/10 | ABCCC reformulou o site e passou a exigir reCAPTCHA: a busca automática por SBB quebrou (PR #43) |
| 23/10 | Em andamento: decisão de migrar o projeto `mimba-analytics` para a organização `lucianomantelli` |

## 3. Arquitetura (resumo; detalhe no CLAUDE.md e nos ADRs)

- **Frontend:** `index.html` único, sem framework nem bundler, GitHub Pages (`main` publica). Workflow `versionar.yml` arquiva as últimas 10 versões em `versions/` (commits "versao arquivada [skip ci]" aparecem sozinhos no remoto: rebase antes de dar push).
- **Backend:** Supabase (Postgres, Edge Functions em Deno, Auth).
- **Multi-tenant por schema:** `cab_<slug>` por cabanha, `public` é o template e também o control-plane (`tenants`, `signups`, `tenant_memberships`, `planos`, `leads`, `staff_mimba`...).
- **Identidade:** Supabase Auth, `tenant_memberships` liga identidade a N cabanhas (perfil `adm`, `vet`, `cab`).
- **Isolamento:** RLS por `tem_acesso_tenant(...)` em `(select ...)`, só `authenticated`. Mudança em auth, RLS, provisionamento ou cross-schema passa pelo subagente `revisor-isolamento`. Migration que altera o template precisa refletir em todos os `cab_*` (skill `nova-migration-tenant`).
- **Mobile:** pasta `mobile/` isolada (Capacitor 8, `package.json` próprio, bundle id `br.com.mimba.app`). `mobile/www/` e os `public/` nativos são gerados.
- **ADRs:** 0001 a 0010 em `docs/adr/` (multi-tenant, auth, provisionamento, cartão do trial, mobile em 3 fases, agente de IA, especialista ABCCC, perfil global, sincronização do Lab, onde mora a Área de Dados).

### Edge Functions em produção (15)
Versionadas no repo (`supabase/functions/`): `agente-ia`, `buscar-abccc`, `capturar-lead`, `convidar-usuario`, `sync-abccc-estatisticas`.
**Só existem no dashboard do Supabase (sem histórico no git):** `analise-sangues`, `provisionar-cabanha`, `asaas-webhook`, `criar-checkout`, `criar-checkout-trial`, `enviar-acesso`, `cobrar-trial`, `portal-faturas`, `portal-atualizar-cartao`, `portal-trocar-plano`. **Risco de deriva** (já mordeu): versionar essas funções é tarefa pendente.

### Planos (confirmado no banco em 29/08)
| Plano | Preço/mês | Animais | Usuários |
|---|---|---|---|
| Potro | R$ 59,90 | 15 | 3 |
| Potro + Agente Mimba | R$ 79,90 | 15 | 3 |
| Arreio | R$ 119,90 | 50 | 8 |
| Arreio + Agente Mimba | R$ 159,90 | 50 | 3 |
| Manada | R$ 397,90 | ilimitado | ilimitado |

Limites aplicados de verdade no banco (trigger `trg_limite_animais` com `fn_checar_limite_animais`, SECURITY DEFINER) e na Edge Function `convidar-usuario`.

## 4. O que foi feito desde 28/08 (sessões de lançamento)

**Correções pós-lançamento (29/08):** logout que não saía sem F5; garanhões duplicados no Cruzamentos (causa: corrida no `renderPlanejadorReprodutivo`, corrigida com índice único parcial em `fontes_cobertura` para `tipo='proprio'`, migration aplicada em todos os `cab_*`); consanguinidade e dossiê "sem dados" (helper `_buscarAncestraisPosCombinado` junta `sangues_linhagem` e `abccc_estatisticas_animal`); botão de alternar modo sumindo no Cruzamentos; embrião aparecendo como garanhão (30/08).

**Limite real por plano (29/08):** bug que travou todo insert de animal por 1 enum sem cast (`situacao::text`) foi pego e corrigido na hora. Mensagem real do banco (`limite_plano_animais:`) chega à UI.

**Admin de leads (29/08):** `admin/leads.html` (app.mimba.com.br/admin/leads.html), acesso só para quem está em `staff_mimba` via `is_staff_mimba()`, policy `leads_staff_leitura`. Revisado pelo `revisor-isolamento`.

**Leads:** `capturar-lead` v6 grava toda falha em `leads_erros` (rate-limit, payload, validação, insert) e corrige bug em que o erro da checagem de rate-limit era ignorado. Pendência aberta: o GA4 registrou 1 `lead_submit` em 28/08 sem linha correspondente em `leads`, causa nunca identificada (o log de runtime expira em 24h).

**Análise de Sangues e Atualizar ABCCC (30/08):** Análise em lotes de 25 (evita 504); "Atualizar ABCCC" sem o corte fixo de 30, com toast persistente e aviso ao fechar a aba. **Ambos foram afetados depois pela mudança da ABCCC (seção 6).**

**Vacinas:** lista de pendências com "ver todos (N)" acima de 8 nomes.

**Cabanha de demonstração "CABANHA DOS SONHOS DA EXPOINTER"** (tenant `49f4e8a5-acb2-4093-bb99-8bfc5309ce5a`, schema `cab_cabanha_dos_sonhos_da_expointer`, plano Manada, status `ativo`, criada por SQL pelo caminho oficial `provisionar_schema_cabanha`, sem Asaas). Bio "CABANHA SIMULADA - SIMBOLOGIA EM ALUSÃO À FINAL EXPOINTER 2026". Admins: Pedro e Luciano. Conteúdo atual: 224 animais = 4 garanhões campeões (Niazzi Universo, La Virgínia Coringa-TE, Las Gurizas Fogonero e Tañido Buenazo, este uruguaio, cadastrado manualmente sem SBB) + 220 éguas (216 importadas por SBB pelo Luciano + 4 fictícias "dos Sonhos"). Vacinas, exames e vermifugação com datas redistribuídas (20 a vencer em 30 dias, 60 vencidas, resto em dia; `animais.prox_vac` e `val_exame` precisam ser sincronizados à mão quando se insere por SQL, o app não os deriva). Linha do tempo populada a partir de `abccc_estatisticas_animal.participacoes` do Lab, **com data aproximada em 28/08 do ano do ciclo** (o Lab só guarda o ano). Observação: 6 dos 10 animais fictícios "em desenvolvimento" eram machos e foram removidos na limpeza dos garanhões.

**Contas de teste para a Apple:** `revisor.apple@mimba.com.br` (admin da Cabanha dos Sonhos) e `revisor.apple.expirado@mimba.com.br` (admin da "Cabanha Pedro Teste Onboarding", marcada `cancelado` para mostrar o bloqueio). Senhas só no App Store Connect (notas de revisão) e com o Pedro. Criadas por INSERT direto em `auth.users` e `auth.identities` (coluna `email` de `identities` é gerada; `confirmed_at` também).

## 5. Lojas

### iOS (App Store)
- Conta Apple Developer Program ativada em 31/08. App criado como "Mimba", `id6807210059`, bundle `br.com.mimba.app`.
- Histórico de revisão: 2.1 (informação, respondida com os 6 itens), 2.3.6 (Age Assurance corrigido para "Nenhum"), depois 2.1(a) crash no iPad ao tocar "Take Photo", 3.1.1 (compra fora do IAP) e demo com assinatura expirada.
- Correções (build 4): os 9 `<input type="file">` deixaram de usar `display:none` (rect zerado derrubava o popover da câmera no iPadOS; padrão "visualmente oculto com 1x1px"); aba e item de menu "Faturamento" (trocar plano e cartão via Asaas) ficam ocultos quando `window.Capacitor` existe (app nativo). Gestão de assinatura é só pelo site.
- **Aprovado em 13/09/2026** ("1.0 for iOS", link `https://apps.apple.com/app/mimba/id6807210059`). Em 14/09 a página pública ainda dava "não encontrado": pode ser liberação manual pendente ("Release This Version") ou propagação. **A confirmar** se já está no ar.
- Build number atual: `CURRENT_PROJECT_VERSION = 5`, `MARKETING_VERSION = 1.0.1` (em `mobile/ios/App/App.xcodeproj/project.pbxproj`). **1.0.1 (5) enviado ao App Store Connect em 14/12/2026** (leva o bootstrap sem base64, PR #44/#45); falta enviar para revisão. Aviso da Apple: a partir de abril/2027 o upload exige o SDK do iOS 27 (Xcode 27).
- Screenshots da ficha em `mobile/screenshots-appstore/` (não commitadas).

### Android (Google Play)
- Conta de desenvolvedor **MimbaTech**, pessoal, vinculada ao Google **`app.mimba@gmail.com`** (não ao `pportella23@gmail.com`; no Chrome está como segunda conta, `/console/u/1`). ID da conta `8320565628138753795`, app Mimba `4973074388293114028`, pacote `br.com.mimba.app`.
- A senha da keystore original foi perdida; foi feito o **reset da chave de upload** (self-service do Play App Signing). Nova keystore em `~/.mimba-keys/mimba-upload-novo.keystore`, alias `mimba-upload`, credenciais em `mobile/android/keystore.properties` (gitignored). Certificado público exportado `mimba-upload-novo.pem`. Fingerprint SHA1 `8C:49:A2:9D:F2:71:BE:EC:AE:57:48:28:1B:18:5F:CD:86:1C:2B:62`.
- Build: JDK 21 obrigatório (`openjdk@21` do Homebrew, keg-only) e `ANDROID_HOME=/opt/homebrew/share/android-commandlinetools`; `./gradlew bundleRelease` em `mobile/android`. `versionCode` atual **4** / `versionName` 1.0.1 (AAB gerado em 14/12/2026, ainda não enviado ao Play Console; 2 e 3 já consumidos; todo upload novo exige código maior, em qualquer faixa).
- Estado em 11/09: Teste interno com versionCode 2 em análise; faixa "Teste fechado - Alpha" tinha rascunho vazio (sem AAB), testadores não vinculados. Foi vinculada a lista "Lista usuários beta testers" e o AAB com versionCode 3 foi enviado pelo Pedro. **Estado depois disso: a confirmar.**
- **Regra do Google para conta pessoal criada após 13/11/2023:** Produção só abre depois de teste fechado com **no mínimo 12 testadores** participando continuamente por **14 dias**, depois "Solicitar a produção" (revisão de até ~7 dias). "Participando" exige instalar e abrir o app (a Google cita "engajamento insuficiente" como motivo de recusa). Hoje a lista tem só 3 pessoas: **faltam ~9 testadores reais**.
- Verificação de desenvolvedor Android (prazo 30/09/2026): o painel informou "todos os apps foram registrados".
- Sempre rodar `npm run sync:ios` e `npm run sync:android` (dentro de `mobile/`) **antes** de qualquer build de loja: o bundle nativo não se atualiza sozinho e já foi enviado defasado uma vez.

## 6. Pendência principal: ABCCC quebrou a integração (reCAPTCHA)

**O que mudou na ABCCC:** o site de pesquisa genealógica foi refeito. `www.cavalocrioulo.org.br/pesquisa/pesquisas.php` agora responde 301 para `/pesquisas/`, cujo formulário (`POST /pesquisas/pesquisa/buscar`) só aceita envio com token de **reCAPTCHA v3** gerado no navegador. Verificado ao vivo em 23/10/2026.

**O que isso afeta:**
- `buscar-abccc` (busca por SBB no cadastro de animal, importação por SBB, nova receptora, fonte de cobertura, onboarding, "Atualizar ABCCC"): corrigido em 01/10 (PR #43, versão 34) para **detectar o bloqueio e responder `indisponivel:true`**, em vez de dizer "não encontrado". O frontend mostra a mensagem honesta e a atualização em lote para no primeiro animal. A busca em si **continua indisponível**.
- `analise-sangues` (consulta da **quinta geração** sob demanda): usa o mesmo fluxo antigo (POST em `/pesquisa/pesquisas.php` para extrair token e depois `quinta_geracao.php`). **Não foi tocada pelo PR #43**; hoje deve devolver `token não obtido` para todo animal novo. Precisa de tratamento equivalente (detectar e avisar) e o frontend da Análise de Sangues deve parar de insistir.
- Pipeline de scraping do Lab (`dados/genealogia/scraper-5geracoes.mjs` e o que alimenta `abccc_estatisticas_animal`): provável impacto para dados novos. **A investigar.** O que já está no Lab continua válido (28.441 de 30.037 animais, cerca de 95%, com árvore de 5 gerações) e é a fonte que mantém consanguinidade e dossiê funcionando para animais conhecidos.
- Animais novos fora do Lab ficam sem genealogia automática.

**Decisão já tomada:** não tentar contornar o reCAPTCHA (é proteção deliberada da ABCCC; gerar token de servidor é inviável e burlar está fora de cogitação).

**Caminhos possíveis (nenhum decidido):**
1. **Contato institucional com a ABCCC** para API oficial, lista de IPs ou parceria (recomendado, é o único caminho sustentável; Luciano e Thiago têm a relação com o meio).
2. Apoiar-se só no que já está no Lab e na sincronização periódica (`sync-abccc-estatisticas`), aceitando defasagem para animais novos.
3. Fluxo assistido: o usuário consulta a ABCCC na página deles e o Mimba só linka/recebe o dado (sem automação de servidor).

## 7. Pendências e riscos (ordem sugerida)

**Críticos**
1. **ABCCC (seção 6):** tratar `analise-sangues`, mapear o Lab, abrir conversa com a ABCCC.
2. **Cobrança do trial pode estar quebrada:** a constraint `tenants_status_check` só aceita `trial | ativo | suspenso | cancelado`, mas `cobrar-trial` e o frontend usam `'bloqueado'`. Se `cobrar-trial` tentar gravar `'bloqueado'` o UPDATE falha. Alinhar código e constraint (ou usar `suspenso`) e testar o fluxo de falha de cobrança.
3. **Virada do Asaas para produção:** trocar `ASAAS_API_KEY`, `ASAAS_BASE_URL=https://api.asaas.com/v3` e **`ASAAS_WEBHOOK_TOKEN`** (webhook de produção cadastrado no painel de produção do Asaas, token novo). Sem o token novo, todo pagamento real é recusado com 401 e nenhuma cabanha provisiona. Cartões tokenizados em sandbox não valem em produção e `cobrar-trial` bloqueia na hora sem retry. **A confirmar se já foi feito.**
4. **Android:** recrutar +9 testadores reais, manter 14 dias, solicitar produção.
5. **iOS:** confirmar se o app está liberado ao público; testar a versão da loja num iPad (foto) e conferir que Faturamento não aparece.

**Importantes**
- Versionar as 10 Edge Functions que só existem no dashboard.
- RLS de escrita permissiva por perfil (qualquer perfil escreve nas tabelas do tenant): achado de segurança registrado, **não corrigido**, precisa do `arquiteto`.
- Separação PRD/staging mais rígida quando houver clientes reais (`ambiente_teste` é só trava de UX; staging e produção usam o mesmo banco).
- UX do limite diário do Agente Mimba (barra de progresso ou donut com hover mostrando consumo e saldo).
- Decisão sobre `mimba-analytics`: transferir para a organização `lucianomantelli` (Pro, mesmo `project ref`, nada muda no código; custa +US$10/mês porque o crédito de compute é por organização) ou apenas dar acesso de membro. A transferência é feita no painel (Project Settings, General, Transfer project), não pelo MCP. Único acoplamento no código: `lab/index.html:355` (URL do projeto).
- Rotinas de higiene: apagar ou arquivar a "Cabanha Pedro Teste Onboarding" quando a Apple não precisar mais da conta expirada; rever `ambiente_teste` da Santa Adelina.
- Agente de IA: itens não feitos (não mencionar o garanhão usado por cobertura/gestação; possível vazamento de jargão técnico em respostas, a reproduzir com exemplos).
- Dívida de documentação: `usuarios_master` é tabela órfã (ADR 0008, destino a decidir); HANDOFF.md deve ser enxugado.
- Analytics: GA4 (`G-RMRYM1G6NK`) e Meta Pixel (`1775014917287009`) só na landing, com consentimento (LGPD); o app não tem analytics.

## 8. Contas, ambientes e onde está cada coisa (sem segredos)

| Coisa | Onde |
|---|---|
| Repo do app | `mimba-app/cabanha`, local `~/Developer/projetos/mimba/cabanha` |
| Repo da landing | `mimba-app/mimba-landing`, local `~/Developer/projetos/mimba/mimba-landing` |
| Deploy do app | push na `main`, GitHub Pages, skill `deploy` (commitar só `index.html` e arquivos da mudança, rebase por causa do `versionar.yml`) |
| Staging | branch `staging`, Cloudflare Pages `mimba-hml.pages.dev` (mesmo banco da produção) |
| Supabase produção | `fmjfvfufkqswweyasjyp` |
| Mimba Lab | `njynlsugmvtuvcczmuld` (hoje na organização Mimba Lab) |
| Play Console | conta MimbaTech, login `app.mimba@gmail.com` |
| App Store Connect | conta Apple Developer do Pedro, app `id6807210059` |
| Keystore Android | `~/.mimba-keys/` (fora do repo), credenciais em `mobile/android/keystore.properties` |
| Secrets de Edge Function | só no Supabase: `SB_MGMT_TOKEN`, `ASAAS_*`, `RESEND_*`, `ANTHROPIC_*`, `SYNC_ABCCC_SHARED_SECRET`, `LAB_*` |
| Admin interno de leads | `app.mimba.com.br/admin/leads.html` (só `staff_mimba`) |
| Lab | `app.mimba.com.br/lab/` (código em `lab/`) |

## 9. Gotchas que já custaram caro

- **Postgres:** `CREATE OR REPLACE FUNCTION` com assinatura diferente cria **sobrecarga** em vez de substituir (quebrou onboarding com PGRST203). Sempre `DROP FUNCTION IF EXISTS <assinatura antiga>` antes.
- **Enum:** `coalesce(coluna_enum, '')` dá erro 22P02; castar para `::text` antes. Isso derrubou todo insert de animal por alguns minutos.
- **Tabelas novas em `public` ganham grant para `anon` por default privileges:** sempre `revoke ... from anon, public` explícito.
- **SQL direto contorna o app:** campos derivados (`animais.prox_vac`, `val_exame`) não são recalculados; sincronizar à mão.
- **Tabelas de tenant sem FK para `animais`** (`vacinacoes`, `exames`, `vermifugacoes`, `medidas`, `eventos_animais`): apagar animal deixa órfãos, limpar à mão.
- **`auth.users` sem FK formal para os schemas:** apagar usuário não cascateia.
- **Capacitor:** `mobile/www` e os `public/` nativos não se atualizam sozinhos. Sincronizar antes de todo build de loja.
- **WebKit no iPad:** nunca esconder `<input type=file>` com `display:none`.
- **Google Play:** versionCode é global por app; conta pessoal nova exige teste fechado de 12 pessoas por 14 dias; o Console pode estar numa conta Google diferente da principal.
- **Apple:** compra de assinatura dentro do app exige IAP (3.1.1); o app nativo esconde troca de plano e cartão. Notas de revisão precisam de credencial de teste funcional.
- **Edge Function:** trocar secret exige redeploy; `verify_jwt=false` só em webhook e funções públicas.
- **Logs do Supabase (`query_logs`) só enxergam as últimas 24h:** para diagnosticar incidente raro, gravar a falha em tabela (padrão `leads_erros`).
- **Drift:** função deployada e repo divergem quando só existe no dashboard (já gerou "erro de processo" documentado no HANDOFF).

## 10. Como retomar numa sessão nova

1. Abrir o Claude Code em `~/Developer/projetos/mimba/cabanha` (carrega `CLAUDE.md` e a memória automática).
2. Dizer: *"Lê `docs/estado-atual.md` e vamos continuar"*. Para contexto de negócio, o Segundo Cérebro tem `negocios/mimba/` (ver `~/Documents/Segundo Cerebro`).
3. Antes de mexer em banco: confirmar que o MCP do Supabase da sessão tem acesso ao projeto `fmjfvfufkqswweyasjyp` (a conexão do app Claude pode estar numa conta Supabase diferente).
4. Primeira ação sugerida: seção 7, item 1 (ABCCC) em paralelo com a verificação dos itens "a confirmar" (Asaas, iOS no ar, testadores do Android).

## 11. Sessões do Claude Code que originaram este documento

| Sessão | Tema |
|---|---|
| Mimba Web App Old (jul) | Roadmap pré-apresentação, bug Gestação/Medidas, staging |
| Refactor spec reprodutivo e roadmap (jul) | Fase 1 do módulo de Reprodução, `fontes_cobertura` |
| Ligar troca de senha in-app ao Supabase Auth (jul) | `salvarTrocarSenha` real via Auth |
| Mimba Landing Page (jul e ago) | `/assinar` com trial e pagamento, `/obrigado` |
| Auditoria de interface e design system (20/08) | Design system, quadros do canvas para o Luciano |
| Área de Dados / "Extração de tabelas Power BI para CSV" (20/08, título enganoso) | Carga ABCCC, Painel Mimba, ADR 0010 |
| Remover dados pessoais hardcoded no form AIE (25/08) | PR #41 |
| Investigar bug de PATCH em usuarios_master (25/08) | PR #42, `preferencias_usuario`, ADR 0008 |
| Mimba Web App (jul a 01/10) | Maior parte do produto, agente de IA, ABCCC e o fix do reCAPTCHA (PR #43) |
| Sessão de lançamento e lojas (28/08 a 14/09) | Itens das seções 4 e 5 |
| Migrar mimba-analytics para lucianomantelli (23/10) | Seção 7, decisão da transferência |
