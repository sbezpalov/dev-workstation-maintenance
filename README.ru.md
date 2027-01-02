# Dev Workstation Maintenance

[![Version](https://img.shields.io/badge/version-1.7.2-blue.svg)](VERSION)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

[English](README.md) · **Русский**

Автоматическое обслуживание рабочего места разработчика на **Windows 11**.

Документы сообщества: [CONTRIBUTING](CONTRIBUTING.ru.md) · [SECURITY](SECURITY.ru.md) · [CHANGELOG](CHANGELOG.md)

Скрипт обновляет инструменты через `winget`, поддерживает **Python/pip** и **npm**-экосистемы, опционально устанавливает **OpenClaw** и настраивает **OpenRouter**, очищает диск от кэшей и временных файлов. Основной сценарий обслуживания работает на **cmd.exe**; модуль очистки диска использует **PowerShell 5+** (встроен в Windows).

Python нужен для IDE и AI-инструментов (Cursor, Antigravity, Claude Code, ChatGPT desktop, Codex CLI, Perplexity, MCP-серверы, расширения VS Code). Детект учитывает **Python Install Manager** (`py`) и игнорирует Store-заглушку в `WindowsApps`.

Интерфейс скриптов локализован: **английский** (по умолчанию) и **русский** (`en` / `ru`). Опция `auto` следует языку интерфейса Windows.

Текущая версия проекта: **1.7.2** (файл [`VERSION`](VERSION), также `VERSION` в `config/project.ini`).

Лицензия: **MIT** — см. [LICENSE](LICENSE).

## Возможности

### Обслуживание (`maintain-dev-workstation.cmd`)

- [Аудит репозиториев и локальных инструментов](#аудит-репозиториев-и-локальных-инструментов) по флагу `--audit`, с дополнительной проверкой документации через ECC
- [Личный профиль разработчика](#личный-профиль-разработчика) для переноса набора на новый компьютер и сверки изменений
- Последовательная обработка пакетов через `winget` (без блокировки MSI)
- По умолчанию установка **на компьютер** (`--scope machine`, все пользователи); см. `WINGET_SCOPE` в `config/project.ini`
- Три режима в `packages.list`: `upgrade` / `install` / `ensure` (внешние установки Python/PHP не дублируются)
- Обновление pip и устаревших pip-пакетов + `pip check` (через `py -3` или реальный `python`)
- Обновление npm и глобальных npm-пакетов + `npm doctor`
- Health-check: Python, pip, Node, npm, Git, Go, PHP, PowerShell, gh, VS Code, OpenClaw
- Опциональный набор AI-инструментов через проверенные WinGet ID: Cursor, Codex, Kimi, Claude, Antigravity, Devin, GitHub Copilot CLI, Windsurf, OpenCode, Aide и Perplexity
- Gemini CLI и DeepSeek Harness через официальные scoped npm-пакеты (`@google/gemini-cli`, `@deepseek-ai/dsh`)
- Опционально: OpenClaw (официальный `install.ps1` или npm)
- Опционально: OpenRouter (API-ключ, env vars, CLI)
- Журналы в `/logs/`, которые Git по умолчанию игнорирует
- Ежемесячный запуск через `schtasks`

### Очистка диска (`clean_disk.cmd` / `clean_disk.ps1`)

- Модульная очистка системного диска для **всех профилей** в `C:\Users\*`
- Три уровня: `safe` → `developer` → `aggressive` (каждый включает предыдущий)
- Кэши GPU: NVIDIA (DXCache, GLCache), AMD (DxCache, DxcCache, VkCache, GLCache, OglpCache), Windows D3DSCache
- Кэши dev-инструментов: pip, npm, Go, Cursor, VS Code, WinGet, NuGet, Gradle, Cargo, pnpm, Yarn
- Опционально: Windows Disk Cleanup (`cleanmgr`), очистка корзины
- Режим `-DryRun`, журнал в `logs/`
- Запрос прав администратора (UAC) для очистки всех профилей

### Локализация (i18n)

- Языки: `en` (по умолчанию), `ru`, `auto` (язык интерфейса Windows)
- Настройка по умолчанию: `LANGUAGE=en` в `config/project.ini`
- Переопределение из CLI: `--language en|ru|auto` (CMD) или `-Language en|ru|auto` (PowerShell)
- Локализованы все пользовательские сообщения: обслуживание, OpenClaw, OpenRouter, optional apps, очистка диска, планировщик

## Требования

- Windows 11 (или Windows 10 с [App Installer](https://apps.microsoft.com/detail/9NBLGGH4NNS1))
- Для аудита достаточно PowerShell 5.1+ и Git в PATH. Для проверки документации нужны также Python 3 и установленный навык ECC `docs-governance`
- Для обновления пакетов нужен `winget` в PATH
- Для `WINGET_SCOPE=machine` (по умолчанию): запуск **от имени администратора** — иначе часть пакетов уйдёт в fallback без `--scope`
- Для pip-блока: Python через `py` (Install Manager) или реальный `python` в PATH (не Store-заглушка); при отсутствии — `ensure` поставит `Python.Python.3.14`
- Для npm-блока: Node.js
- Для OpenClaw installer и очистки диска: PowerShell 5+ (встроен в Windows)
- Для очистки всех профилей: права администратора

## Быстрый старт

```cmd
git clone https://github.com/sbezpalov/dev-workstation-maintenance.git
cd dev-workstation-maintenance

:: Проверить соседние репозитории и локальные инструменты
maintain-dev-workstation.cmd --audit --language ru

:: Просмотр без изменений
maintain-dev-workstation.cmd --dry-run

:: Полное обслуживание
maintain-dev-workstation.cmd

:: Очистка диска (dry-run, уровень из config\cleanup.ini)
clean_disk.cmd -DryRun
```

## Использование

### Обслуживание

```cmd
maintain-dev-workstation.cmd [options]
```

| Флаг | Описание |
|------|----------|
| `--dry-run` | Показать план без изменений |
| `--audit` | Только проверка репозиториев и локальных инструментов |
| `--profile ДЕЙСТВИЕ` | Сохранить, показать, сверить или обновить личный набор разработчика |
| `--fetch` | Перед сравнением обновить локальную ссылку на отслеживаемую удалённую ветку |
| `--check-remotes` | Проверить все remote, сверить локальные ветки и ссылки на удалённые ветки с сервером |
| `--check-tools` | Проверить версии, запуск известных команд и описание навыков |
| `--root DIR` | Выбрать один репозиторий или папку проектов для аудита или сбора профиля |
| `--docs` | Включить полную детерминированную проверку ECC в аудит |
| `--json` | Вывести результат аудита или работы с профилем в JSON |
| `--strict` | Возвращать код 1 и при предупреждениях аудита |
| `--skip-winget` | Пропустить обновления winget |
| `--skip-pip` | Пропустить pip upgrade / check |
| `--skip-npm` | Пропустить npm update / doctor |
| `--with-cursor` | Установить / обновить Cursor IDE |
| `--with-antigravity` | Установить / обновить Antigravity IDE |
| `--with-antigravity-cli` | Установить / обновить Antigravity CLI |
| `--with-antigravity-ide` | Установить / обновить Antigravity IDE |
| `--with-claude` | Установить / обновить Claude (desktop) |
| `--with-claude-code` | Установить / обновить Claude Code CLI |
| `--with-chatgpt` | Установить / обновить Codex desktop (пакет ChatGPT) |
| `--with-codex-cli` | Установить / обновить Codex CLI (отдельный терминальный агент) |
| `--with-codex` | Установить / обновить Codex desktop и Codex CLI |
| `--with-kimi` | Установить / обновить Kimi Code desktop и CLI |
| `--with-gemini-cli` | Установить / обновить Gemini CLI из официального npm-пакета |
| `--with-deepseek-harness` | Установить / обновить DeepSeek Harness (`dsh`) |
| `--with-devin` | Установить / обновить Devin desktop и CLI |
| `--with-copilot-cli` | Установить / обновить GitHub Copilot CLI |
| `--with-windsurf` | Установить / обновить Windsurf IDE |
| `--with-opencode` | Установить / обновить OpenCode desktop и CLI |
| `--with-aide` | Установить / обновить Aide IDE |
| `--with-perplexity` | Установить / обновить Perplexity |
| `--with-perplexity-comet` | Установить / обновить Perplexity Comet |
| `--with-ai-apps` | Все опциональные AI-приложения выше |
| `--with-openclaw` | Установить OpenClaw |
| `--openclaw-onboard` | Полная установка OpenClaw с onboarding |
| `--openclaw-npm` | OpenClaw через npm вместо install.ps1 |
| `--with-openrouter` | Настроить OpenRouter + CLI |
| `--openrouter-key KEY` | API-ключ OpenRouter (`sk-or-v1-...`) |
| `--language en\|ru\|auto` | Язык интерфейса (по умолчанию: `en`) |
| `--scope machine\|user\|auto` | Область winget: на компьютер / на пользователя / как решит winget (по умолчанию: `machine`) |
| `--help` | Справка |

### Аудит репозиториев и локальных инструментов

`--audit` работает без прав администратора. По умолчанию он использует локальные данные. Аудит не устанавливает пакеты, не запускает очистку и не создаёт журнал обслуживания. Флаги установки и обновления пакетов с ним несовместимы.

```cmd
maintain-dev-workstation.cmd --audit --root . --language ru
maintain-dev-workstation.cmd --audit --root "D:\Мои проекты" --docs --language ru
maintain-dev-workstation.cmd --audit --root . --check-remotes --language ru
maintain-dev-workstation.cmd --audit --fetch --check-remotes --check-tools --dry-run --language ru
maintain-dev-workstation.cmd --audit --fetch --check-remotes --check-tools --docs --strict --json > "%TEMP%\workspace-audit.json"
```

По умолчанию проверяется родительская папка этого инструмента. Если у выбранной папки есть `.git`, проверяется только она. Иначе поиск охватывает непосредственные дочерние каталоги с файлом или папкой `.git`, включая связанные рабочие деревья. Ссылки и junction среди дочерних папок попадают в `skippedDirectories`. Пустая выборка даёт код 1.

- **Git.** Значения `+N -M` показывают опережение и отставание от локальной копии upstream. Данные актуальны на момент последней синхронизации. Отставание даёт предупреждение, конфликт или недоступный репозиторий — ошибку. Локальные изменения, отсутствие upstream или README показаны для сведения. Состояние вложенных подмодулей не проверяется. Если у отслеживаемых файлов задан атрибут `filter`, аудит пропускает `git status` и выдаёт предупреждение. В этом случае `dirty` равно `null`.
- **Инструменты.** По умолчанию проверяется наличие команд в PATH, целей простых обёрток CMD и файлов `SKILL.md` в каталогах навыков `.agents` и `.codex` пользователя. Git и Python уже учтены скриптом.
- **Документация.** С `--docs` нужны `python` или `python3` в PATH и доверенный `docs-governance/scripts/audit-docs.py` из каталога навыков пользователя. ECC получает `--scope full` и сам применяет профиль рабочей области. Сообщения INFO о необязательных документах не влияют на результат. Предупреждения и ошибки сгруппированы по разделам. Сбой, пропуск или истечение времени ожидания ECC приводят к коду 1. Для просмотра деталей запустите установленный скрипт ECC с `--root` нужного проекта. Проверка ссылок и структуры не подтверждает смысловую актуальность текста.

JSON по схеме версии 1 содержит версию инструмента `toolVersion`, время запуска `startedAtUtc` и результаты в массивах `tools` и `repositories`. В `summary` поля `dirty`, `ahead`, `behind` и `conflicts` считают репозитории. Поля `warnings` и `errors` считают объекты по наивысшей серьёзности, а `docsWarnings` и `docsErrors` — замечания ECC. Поле `docsChecked` показывает число завершённых проверок ECC. Код в `exitCode` совпадает с кодом процесса. Отчёт содержит локальный путь, имена проектов и веток. Перед отправкой проверьте его содержимое.

#### Проверка актуальности веток

`--fetch` запускает Git только для удалённой ветки, которую отслеживает текущая ветка проекта. Git загружает объекты и обновляет её ссылку в `refs/remotes`. Слияния, переключения веток, обновления тегов, удаления ссылок и записи `FETCH_HEAD` нет. Локальные коммиты, индекс, рабочие файлы и подмодули сохраняются. Лимит ожидания одного fetch — 60 секунд.

Если ветка не отслеживает удалённую, проверка пропускается с предупреждением. При сбое `git.fetch` сообщает статус, `git.fetchReason` при наличии уточняет причину. Значения `ahead` и `behind` становятся `null`. Остальные репозитории проверяются дальше. Сводка разделяет `fetched`, `fetchFailed` и `fetchSkipped`. Настройте доступ к серверу в Git заранее, аудит не запрашивает пароль.

#### Проверка всех remote и веток

`--check-remotes` [проверяет каждый remote](lib/audit-remotes.ps1) только на чтение, даже если его не использует ни одна локальная ветка. Git запрашивает первый действующий адрес получения через `git ls-remote --symref` с лимитом ожидания 60 секунд. Аудит сверяет имена веток и полные хеши коммитов. Отдельные адреса отправки отмечаются в отчёте без подключения к ним и без проверки прав записи. С флагом `--fetch` сначала обновится upstream текущей ветки. Остальные ссылки сохранятся.

| Результат в `git.remoteCheck.remotes[]` | Что проверить |
|---|---|
| `failed` или `timeout` в поле `status` | Посмотрите причину в `reason`, если она известна. Перенаправление, сбой авторизации или недоступность дополнительного remote считаются ошибкой. Для недоступного сервера число веток равно `null` |
| `changed` | Локальная ссылка и сервер указывают на разные коммиты. Перед обновлением сравните историю |
| `missing` или `stale` | Локально отсутствует ожидаемая ссылка или сервер не показал ранее известную ветку. Перед удалением проверьте права доступа |
| `headMismatch`, `duplicateOf` или несколько адресов получения | Проверьте локальный указатель на ветку по умолчанию и настройки remote |
| `excluded` | Число веток за пределами refspec. Поддерживаются точные имена, шаблоны и исключения с сохранением имён веток. Для других схем выдаётся предупреждение `mapping` |

Расхождения, дубли адресов и отсутствие remote дают предупреждение. Флаг `--strict` возвращает код 1 и при предупреждениях. В консоли выводится до пяти имён на каждый тип расхождения. В JSON доступны полные списки, результаты по локальным веткам в `git.remoteCheck.branches[]` и сводка в `summary.remoteChecks`.

Для сравнения с upstream используется коммит, указанный сервером. Если его нет локально, счётчики остаются `null`. Для ветки без upstream статус `contained` означает, что её история уже входит в опубликованную ветку. При отсутствии подтверждения выводится `untracked`. Оба статуса информационные. Поля `summary.ahead` и `summary.behind` по-прежнему считают репозитории по текущей ветке.

#### Проверка инструментов

`--check-tools` выполняет короткие проверки из [встроенного списка](lib/audit-probes.ps1). В [каталоге инструментов](config/audit-tools.list) указываются обязательность, тип, имя и при необходимости минимальная версия, например `optional|command|node|22.0.0` или `required|skill|repo-tidy`. Допустимы от двух до четырёх числовых компонентов. Строки каталога не выполняются как команды. Проверка не запрашивает новейшие версии в интернете.

| Объект | Что проверяется |
|---|---|
| Известный CLI | Код завершения и ожидаемый вывод версии или справки. Для некоторых обёрток версия берётся из установленного пакета |
| Impeccable для Windows | Версия CLI и контрольная сумма движка по локальному манифесту, без загрузки |
| Ghidra | Файлы запуска, версия приложения и совместимость Java, без запуска GUI |
| Навык | Имя, описание и содержимое `SKILL.md`, без исполнения инструкций |

В JSON поле `status` инструмента описывает его наличие, а `check.status` — результат проверки. Если нет номера версии, `check.revision` может содержать сокращённый SHA-256 файла. Отпечаток не подтверждает соответствие минимуму. Отсутствие, сбой, версия ниже минимума или невозможность проверки дают ошибку для `required` и предупреждение для `optional`. Счётчики `probesPassed`, `probesFailed`, `probesSkipped` и `versions` приведены в сводке.

С `--dry-run` аудит показывает план для `--fetch`, `--check-remotes` и `--check-tools` без подключения к серверам и запуска проверяемых инструментов. Локальные проверки Git и явно запрошенная проверка ECC продолжают работать. Для собственного списка запустите [скрипт PowerShell](audit-workspace.ps1) напрямую.

```powershell
./audit-workspace.ps1 -Root . -ToolsFile ./config/audit-tools.list -Fetch -CheckRemotes -CheckTools -Docs -Strict -Json
```

### Личный профиль разработчика

Запускайте от обычного пользователя. По умолчанию утилита проверяет родительскую папку проекта, как и `--audit`. Если указали `--root`, используйте его и для последующих сверок.

```cmd
maintain-dev-workstation.cmd --profile save --dry-run --language ru
maintain-dev-workstation.cmd --profile save --language ru
maintain-dev-workstation.cmd --profile show --language ru
maintain-dev-workstation.cmd --profile check --language ru
maintain-dev-workstation.cmd --profile update --language ru
```

| Действие | Результат |
|---|---|
| `save` | Создать `developer-profile.json`. Повторный запуск защищает файл от перезаписи |
| `show` | Показать сохранённый список без повторного сбора. С `--json` данные доступны в `profile.entries` |
| `check` | Сравнить с текущим ПК. `missing` показывает, что восстановить, `changed` выводит обе версии, `added` перечисляет новые позиции. В JSON см. `differences` с полями `expected` и `current` |
| `update` | Принять текущий набор после проверки отличий. Предыдущая отличающаяся версия сохраняется в `developer-profile.previous.json`. При ошибке сбора исходный файл остаётся целым |

В Windows файлы хранятся в `%USERPROFILE%\AppData\Local\dev-workstation-maintenance`. В [скрипте PowerShell](developer-profile.ps1) можно передать `-ProfileDirectory` с абсолютным локальным путём вне Git. На других платформах папка по умолчанию — `~/.local/share/dev-workstation-maintenance`. Считайте эти файлы личными. Подробности приведены в [политике безопасности](SECURITY.ru.md#личный-профиль-разработчика).

Для переноса отдельно скопируйте личную папку, запустите `--profile check --root "D:\Projects"` для существующего каталога и восстановите недостающее из доверенных источников. Перед обновлением профиля повторите сверку. Идентификаторы пакетов подсказывают способ установки. По `github:owner/project` можно найти исходный проект на GitHub. Для `manual` выберите источник самостоятельно. Отдельно сохраните историю Git репозиториев без remote.

[Модуль сбора](lib/profile-inventory.ps1) учитывает ветки и коммиты, инструменты аудита, локальные команды, некоторые настольные приложения, навыки по клиентам, расширения редакторов, явно установленные пакеты Python, глобальные пакеты npm, имена подключений MCP и включённые плагины Codex. Если доступна версия или отпечаток, модуль сохраняет их. Он проверяет известные каталоги и форматы, поэтому нестандартная установка может отсутствовать в списке.

`save`, `check` и `update` используют встроенные проверки `--check-tools`. Проверьте, что в PATH находятся доверенные программы. Для предварительного подсчёта без записи и запуска проверяемых команд добавьте `--dry-run` к `save` или `update`. Профиль не устанавливает пакеты, не выполняет Git fetch, не удаляет файлы проектов и не запускает обслуживание. При отличиях `check` возвращает код 1. Код 2 означает ошибку параметров или незавершённую операцию.

Для дополнительных источников создайте рядом с профилем необязательный файл `developer-profile.sources.json`. Задайте `developerProfileSources` равным `1`. Остальные поля — необязательные объекты JSON. Если каталога из настроек нет, `check` покажет, что нужно восстановить. Перед сохранением или обновлением создайте каталог или скорректируйте настройки.

| Поле | Пример пары ключа и значения |
|---|---|
| `roots` | `extras` → `Projects/extra`, каталог относительно домашней папки с разделителем `/` |
| `refs` | `extras` → `refs/snapshots/`, префикс локальных ссылок Git в дополнительном каталоге |
| `commands` | `demo-cli` → `repo:demo`, команда из PATH и подсказка для установки. Допустимы префиксы `winget`, `npm`, `pip`, `repo`, `local` и `manual` |

### Очистка диска

```cmd
clean_disk.cmd [options]
```

| Параметр | Описание |
|----------|----------|
| `-DryRun` / `--dry-run` | Показать план без удаления |
| `-Tier` / `--tier safe\|developer\|aggressive` | Уровень очистки (переопределяет `config\cleanup.ini`) |
| `-Language` / `--language en\|ru\|auto` | Язык интерфейса |
| `--pause` | Оставить окно CMD открытым после завершения очистки |
| `--help` / `-h` / `/?` | Показать справку без запуска очистки |

Уровни очистки:

| Уровень | Что удаляется |
|---------|---------------|
| `safe` | Temp, кэши шейдеров GPU (NVIDIA / AMD / Windows), `*.tmp` / `*.dmp` в корне профиля |
| `developer` | + кэши pip, npm, Go, IDE (Cursor, VS Code), WinGet, Internet / Web cache |
| `aggressive` | + NuGet, Gradle, Cargo, pnpm, Yarn (перекачка при следующем использовании) |

### OpenClaw

```cmd
install-openclaw.cmd [--quick|--no-onboard] [--language en|ru|auto]
```

| Флаг | Описание |
|------|----------|
| `--quick` | Установка без интерактивного onboarding |
| `--no-onboard` | Псевдоним для `--quick` |
| `--language en\|ru\|auto` | Язык сообщений |
| `--help` | Показать справку без установки |

### Примеры

```cmd
:: Только dev-инструменты
maintain-dev-workstation.cmd

:: С русским интерфейсом
maintain-dev-workstation.cmd --language ru --dry-run

:: AI IDE и desktop-приложения (без OpenClaw)
maintain-dev-workstation.cmd --with-cursor --with-claude-code --with-perplexity

:: Полный AI-набор из optional-apps.list + optional-cli.list
maintain-dev-workstation.cmd --with-ai-apps

:: Выборочный набор с desktop и CLI-инструментами
maintain-dev-workstation.cmd --with-codex --with-kimi --with-gemini-cli --with-copilot-cli

:: DeepSeek Harness CLI/web runtime
maintain-dev-workstation.cmd --with-deepseek-harness

:: OpenClaw + OpenRouter
maintain-dev-workstation.cmd --with-openclaw --with-openrouter --openrouter-key sk-or-v1-XXX

:: Официальный установщик OpenClaw отдельно
install-openclaw.cmd
install-openclaw.cmd --quick

:: Очистка диска: агрессивный уровень, dry-run
clean_disk.cmd -DryRun -Tier aggressive

:: Очистка с русским интерфейсом
clean_disk.cmd --language ru -DryRun
```

## Конфигурация

### `config/project.ini`

Общие настройки проекта:

```ini
# UI language: en | ru | auto  (default: en)
LANGUAGE=en

# SemVer (also in root VERSION file)
VERSION=1.7.2

# winget: machine | user | auto
# machine = на компьютер / всех пользователей (по умолчанию; обычно нужен Administrator)
WINGET_SCOPE=machine
```

### `config/packages.list`

Список пакетов winget. Формат: `ACTION|WINGET_ID|DISPLAY_NAME[|PROBE]`

Текущий базовый стек:

```
upgrade|OpenJS.NodeJS.LTS|Node.js LTS
ensure|Python.Python.3.14|Python 3.14|py
upgrade|Microsoft.PowerShell|PowerShell 7
install|GoLang.Go|Go
upgrade|Microsoft.VisualStudioCode|Visual Studio Code
ensure|PHP.PHP.NTS.8.5|PHP 8.5 NTS|php
upgrade|Git.Git|Git
upgrade|GitHub.cli|GitHub CLI
```

| ACTION | Поведение |
|--------|-----------|
| `upgrade` | `winget upgrade` (пакет ожидается из winget) |
| `install` | `winget install` (если ещё нет) |
| `ensure` | если `PROBE` есть в PATH и реально работает — пропуск (внешнее управление); иначе `winget install` |

**Зачем `ensure`:** Python часто стоит через **Python Install Manager** (`py`), PHP — вручную (`C:\Program Files\PHP\...`). Скрипт не ставит второй экземпляр рядом с рабочей установкой.

### `config/optional.ini`

```ini
# CLI agents
INSTALL_OPENCLAW=0
INSTALL_OPENROUTER=0
OPENCLAW_ONBOARD=0
OPENCLAW_INSTALL_METHOD=installer
OPENROUTER_CLI_PACKAGE=@openrouter/cli

# AI desktop / IDE (winget)
INSTALL_CURSOR=0
INSTALL_ANTIGRAVITY=0
INSTALL_ANTIGRAVITY_CLI=0
INSTALL_ANTIGRAVITY_IDE=0
INSTALL_CLAUDE_DESKTOP=0
INSTALL_CLAUDE_CODE=0
INSTALL_CHATGPT=0
INSTALL_CODEX_CLI=0
INSTALL_KIMI_DESKTOP=0
INSTALL_KIMI_CLI=0
INSTALL_DEVIN_DESKTOP=0
INSTALL_DEVIN_CLI=0
INSTALL_COPILOT_CLI=0
INSTALL_WINDSURF=0
INSTALL_OPENCODE_DESKTOP=0
INSTALL_OPENCODE_CLI=0
INSTALL_AIDE=0
INSTALL_GEMINI_CLI=0
INSTALL_DEEPSEEK_HARNESS=0
INSTALL_PERPLEXITY=0
INSTALL_PERPLEXITY_COMET=0
```

### `config/optional-apps.list`

Список AI desktop / IDE приложений для winget. Формат: `FLAG|WINGET_ID|DISPLAY_NAME|CLI_TOOL|CLI_CMD`

```
INSTALL_CURSOR|Anysphere.Cursor|Cursor|cursor|cursor --version
INSTALL_CLAUDE_CODE|Anthropic.ClaudeCode|Claude Code|claude|claude --version
INSTALL_CHATGPT|OpenAI.ChatGPT|Codex desktop (ChatGPT)||
INSTALL_CODEX_CLI|OpenAI.Codex|Codex CLI|codex|codex --version
```

> **ChatGPT vs Codex:** пакет `OpenAI.ChatGPT` предоставляет desktop-интерфейс OpenAI, включающий Codex. **Codex CLI** остаётся отдельным пакетом (`--with-codex-cli`).

Флаги из `optional.ini` или CLI (`--with-cursor`, `--with-chatgpt`, `--with-codex-cli` и т.д.) включают установку / обновление соответствующей строки.

WinGet ID в этом списке повторно проверены локально 13.11.2026. `config/optional-cli.list` — аналогичный список официальных scoped npm-пакетов; сейчас в нём находятся Gemini CLI и DeepSeek Harness, поскольку проверенных WinGet-пакетов для них нет.

### `config/optional-cli.list`

Официальные AI CLI, распространяемые через npm. Формат: `FLAG|NPM_PACKAGE|DISPLAY_NAME|CLI_TOOL|CLI_CMD`

```
INSTALL_GEMINI_CLI|@google/gemini-cli|Gemini CLI|gemini|gemini --version
INSTALL_DEEPSEEK_HARNESS|@deepseek-ai/dsh|DeepSeek Harness|dsh|dsh --version
```

Cursor Agent (`cursor-agent`) нативно этим Windows-скриптом не устанавливается: официальный установщик Cursor CLI поддерживает macOS, Linux и Windows через WSL. Cursor IDE и его launcher `cursor` здесь поддерживаются.

### DeepSeek Harness и ECC

`--with-deepseek-harness` устанавливает официальный пакет `@deepseek-ai/dsh` и проверяет `dsh --version`. DSH нативно обнаруживает `SKILL.md` в проектных и пользовательских каталогах `.dsh/skills` / `.agents/skills`, поэтому конвертация skills не требуется.

Интеграция ECC hooks намеренно не автоматизирована: она сохраняет абсолютный путь проверенного checkout ECC и меняет выбранный профиль DSH. Конфигурация bridge генерируется из этого checkout, после чего `@deepseek-ai/dsh-hooks-claude-code` подключается через корневой `insert` в `cordis.patch.yml` профиля. Результат обязательно проверяется командой `dsh --profile PROFILE --dump-config`: ошибка композиции может попасть только в stderr при коде завершения 0.

### `config/cleanup.ini`

Профиль очистки диска:

```ini
CLEANUP_TIER=developer
LANGUAGE=en            # fallback; основной язык — config\project.ini

RUN_CLEANMGR=1
CLEANMGR_SAGESET=65535
CLEAR_RECYCLE_BIN=1
CLEAR_LOOSE_FILES=1
```

Перед первым запуском `cleanmgr` выполните один раз вручную:

```cmd
cleanmgr /sageset:65535
```

### `config/cleanup.list`

Цели очистки. Формат: `MIN_TIER|SCOPE|PATH|NAME_KEY`

```
safe|user|AppData\Local\Temp|user_temp
safe|user|AppData\Local\NVIDIA\DXCache|nvidia_dxcache
developer|user|AppData\Local\pip\cache|pip_cache
aggressive|user|.nuget\packages|nuget_packages
```

- `SCOPE`: `user` (для каждого профиля в `C:\Users`) или `system` (один раз)
- `NAME_KEY`: ключ локализации (префикс `target.` в `lib/i18n-data.ps1`)

### `config/secrets.env`

Скопируйте `secrets.env.example` → `secrets.env` и добавьте ключи:

```ini
OPENROUTER_API_KEY=sk-or-v1-your-key-here
```

> `secrets.env` и `/logs/` в `.gitignore` — не коммитьте ключи и журналы.

## Автозапуск (ежемесячно)

Предпросмотр без прав администратора:

```cmd
register-scheduled-task.cmd --dry-run
```

Запустите **от имени администратора** один раз для регистрации:

```cmd
register-scheduled-task.cmd
```

Опции: `--dry-run`, `--language en|ru|auto`, `--help`.

Задача `DevWorkstationMaintenance` выполняется 1-го числа каждого месяца в 09:00.

## Коды завершения

| Код | Значение |
|-----|----------|
| `0` | Успех. При аудите допустимы предупреждения без `--strict` |
| `1` | Отличия профиля, невыполненные предварительные условия, ошибка локализации, отмена UAC, сбой обслуживания, ошибка аудита или предупреждение с `--strict` |
| `2` | Недопустимый аргумент, корневая папка, конфигурация или незавершённая операция с профилем |

## Структура проекта

```
dev-workstation-maintenance/
├── LICENSE                        # MIT
├── VERSION                        # SemVer проекта (сейчас 1.7.2)
├── CHANGELOG.md                   # История изменений (Keep a Changelog)
├── SECURITY.md / SECURITY.ru.md   # Политика безопасности (вкладка Security)
├── CONTRIBUTING.md / .ru.md       # Как участвовать в проекте
├── README.md                      # English (по умолчанию)
├── README.ru.md                   # Русский
├── .editorconfig                  # Правила кодировки и отступов для редакторов
├── .gitattributes                 # Правила переносов строк (CRLF для CMD/PS1, LF для YAML)
├── .github/
│   ├── PULL_REQUEST_TEMPLATE.md
│   ├── ISSUE_TEMPLATE/            # bug / feature + config
│   └── workflows/validate.yml     # CI на Windows (PS 5.1 и 7), Linux и macOS
├── maintain-dev-workstation.cmd   # Главный скрипт обслуживания
├── audit-workspace.ps1            # Аудит проектов и инструментов
├── developer-profile.ps1          # Команды личного профиля
├── install-privacy-hook.ps1       # Установка локального хука Git
├── clean_disk.cmd                 # Лаунчер очистки диска
├── clean_disk.ps1                 # Оркестратор очистки (PowerShell)
├── install-openclaw.cmd           # Официальный установщик OpenClaw
├── register-scheduled-task.cmd    # Регистрация задачи в планировщике
├── config/
│   ├── audit-tools.list           # Команды и навыки для проверки
│   ├── project.ini                # Общие настройки (язык, версия, winget scope)
│   ├── packages.list              # Пакеты winget (базовый dev-стек)
│   ├── optional.ini               # Флаги опциональных сервисов
│   ├── optional-apps.list         # Опциональные AI IDE / desktop apps
│   ├── optional-cli.list          # Официальные AI CLI из npm
│   ├── cleanup.ini                # Профиль очистки диска
│   ├── cleanup.list               # Цели очистки (tier / scope / path)
│   └── secrets.env.example        # Шаблон секретов
├── lib/
│   ├── audit-tools.ps1            # Поиск команд, обёрток и навыков
│   ├── audit-probes.ps1           # Правила проверки версий и запуска
│   ├── audit-remotes.ps1          # Сверка remote и веток только на чтение
│   ├── workspace-audit.ps1        # Проверки Git и ECC, сводка
│   ├── developer-profile.ps1      # Хранение и сравнение профилей
│   ├── profile-inventory.ps1      # Сбор локальных метаданных
│   ├── public_guard.py            # Локальная проверка объектов Git
│   ├── i18n.ps1                   # Ядро локализации (PowerShell)
│   ├── i18n-data.ps1              # Строки ru / en
│   ├── i18n-export.ps1            # Экспорт I18N_* для CMD (+ apply-скрипт)
│   ├── i18n.cmd                   # Загрузчик локализации для CMD
│   ├── optional-apps.cmd          # Опциональные AI desktop / IDE приложения (winget)
│   ├── optional-cli.cmd           # Официальные AI CLI из npm
│   ├── optional-ai.cmd            # OpenClaw / OpenRouter
│   ├── cleanup-common.ps1         # Общие функции очистки
│   ├── cleanup-user.ps1           # Очистка профилей пользователей
│   ├── cleanup-system.ps1         # cleanmgr, корзина, системные пути
│   └── cleanup-i18n.ps1           # Обёртка совместимости → i18n.ps1
├── tests/
│   ├── audit.ps1                  # Проверки на временных репозиториях
│   ├── profile.ps1                # Тесты переноса и хранения профиля
│   ├── audit-fetch.ps1            # Локальная проверка git fetch
│   ├── audit-remotes.ps1          # Проверки remote и веток без сети
│   ├── audit-probes.ps1           # Проверки инструментов и версий
│   ├── privacy.ps1                # Проверки на вымышленных данных
│   ├── public-index.ps1           # Проверка файлов в индексе Git
│   ├── test_public_guard.py       # Тесты истории и хука без сети
│   └── validate.ps1               # Проверки синтаксиса, кодировки, схем, i18n, очистки и CLI
└── logs/                          # Журналы (игнорируется git: /logs/)
```

## OpenRouter и Claude Code

При настройке OpenRouter скрипт сохраняет в пользовательское окружение:

- `OPENROUTER_API_KEY`
- `ANTHROPIC_BASE_URL=https://openrouter.ai/api`
- `ANTHROPIC_AUTH_TOKEN`
- `ANTHROPIC_API_KEY=` (пустая строка — важно для Claude Code)

После установки **перезапустите терминал**.

## Проверка проекта

После добавления нужных файлов в индекс запустите проверки через Windows PowerShell 5.1 или PowerShell 7. Для проверки проекта нужны Git и Python 3.8+ в PATH.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\validate.ps1
pwsh -NoProfile -File .\tests\validate.ps1
```

Проверяются синтаксис PowerShell, наличие UTF-8 BOM в `.ps1`-файлах с не-ASCII символами, переносы строк CRLF в `.cmd`, паритет ключей и плейсхолдеров локализации, схемы конфигурации и ограничения безопасности, дубликаты package ID, unit-проверки очистки диска (включая защиту от reparse points), согласованность версии, полный round-trip i18n в CMD и интеграционные/security-проверки CLI. GitHub Actions запускает проверки на Windows (PowerShell 5.1 и 7), а переносимые проверки — на Linux и macOS.

Проверка ищет [личные данные](SECURITY.ru.md#проверка-данных-в-git) в индексе Git без вывода совпадений. Храните отчёты и личные списки инструментов вне Git. Штатный [каталог инструментов](config/audit-tools.list) открыт для всех. Скрипту `audit-workspace.ps1` можно передать личный список из другого каталога через `-ToolsFile`.

### Проверка перед отправкой

Запустите [установщик](install-privacy-hook.ps1) из доверенной копии этого проекта. Сначала проверьте план, затем включите защиту один раз в каждом нужном клоне.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-privacy-hook.ps1 -DryRun -Language ru
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-privacy-hook.ps1 -Language ru
```

Локальный хук `pre-push` проверяет отправляемые коммиты и теги, включая файлы, удалённые до последнего коммита. Он остановит отправку, если найдёт приватные данные, нечитаемый файл или личный адрес из настроек Git в новых метаданных. Установщик сохраняет существующие хуки и пользовательские пути. Перед установкой изучите [возможности и ограничения](SECURITY.ru.md#проверка-данных-в-git).

## Безопасность

- Подробности и ответственное раскрытие: [SECURITY.ru.md](SECURITY.ru.md) / [SECURITY.md](SECURITY.md).
- Для API-ключей предпочтителен `config/secrets.env` (шаблон — `secrets.env.example`). Опция `--openrouter-key` удобна, но ключ может остаться в истории оболочки и быть виден при инспекции процессов.
- `.gitignore` исключает `secrets.env` и `/logs/` по умолчанию. Перед отправкой просмотрите индекс и историю коммитов.
- Скрипт не логирует значения API-ключей в `logs/` (в т.ч. вывод `reg add` при записи user env подавляется).
- UAC для MSI-инсталляторов и фактической очистки всех профилей — штатное поведение Windows.
- `-DryRun` у очистки диска только показывает план, не удаляет файлы и не запрашивает UAC.
- Пути очистки ограничены соответствующим профилем пользователя или `%SystemRoot%`; ссылки и reparse points пропускаются.

## Лицензия

Проект распространяется под лицензией **[MIT](LICENSE)** (SPDX: `MIT`).

Copyright (c) 2026 [Sergey Bezpalov](https://github.com/sbezpalov) <copyright@bezpalov.com>

Разрешено свободно использовать, копировать, изменять, распространять и продавать копии при сохранении текста copyright и самого текста лицензии. ПО предоставляется «как есть», без гарантий.

Полный текст: файл [LICENSE](LICENSE) в корне репозитория.

## Автор

[Sergey Bezpalov](https://github.com/sbezpalov)
