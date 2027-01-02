# Участие в проекте

[English](CONTRIBUTING.md) · **Русский**

Спасибо за вклад в **Dev Workstation Maintenance**.

## Перед стартом

1. Прочитайте [README.ru.md](README.ru.md) и [SECURITY.ru.md](SECURITY.ru.md)
2. Проверьте существующие issue / PR
3. Вопросы безопасности — только по [SECURITY.ru.md](SECURITY.ru.md), **без** публичного issue

## Окружение

```cmd
git clone https://github.com/sbezpalov/dev-workstation-maintenance.git
cd dev-workstation-maintenance
copy config\secrets.env.example config\secrets.env
```

- Windows 11 (или Windows 10 с App Installer / `winget`)
- Не коммитьте `config/secrets.env` и содержимое `logs/`
- Храните профили, настройки источников и списки восстановления вне Git. В [тестах профиля](tests/profile.ps1) используйте вымышленные данные.
- Для проверки проекта нужны Git и Python 3.8+. При желании включите [проверку перед отправкой](README.ru.md#проверка-перед-отправкой) в каждом клоне отдельно. [Тесты хука](tests/test_public_guard.py) отправляют данные только во временный репозиторий на диске.
- Для тестов предпочитайте `--dry-run` / `-DryRun`
- Перед отправкой изменений запустите проверки в Windows PowerShell 5.1 и PowerShell 7:
  `powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\validate.ps1` и `pwsh -NoProfile -File .\tests\validate.ps1`

## Как помочь

### Баги

В issue укажите:

- Сборку ОС и запуск с повышенными правами (да/нет)
- Точную командную строку
- Фрагмент лога из `logs/` **без секретов**

### Фичи

Опишите проблему, предлагаемый флаг/конфиг и соответствие модели `cmd` + `winget` + опциональный PowerShell.

### Pull request

1. Ветка от default branch
2. Узкий scope (одна задача на PR)
3. Обновляйте документацию при смене поведения (`README.md`, `README.ru.md`, строки в `lib/i18n-data.ps1`)
4. Для пользовательских изменений — bump `VERSION` + `VERSION` в `config/project.ini` и запись в [CHANGELOG.md](CHANGELOG.md)
5. Заполните PR template

## Правила кода

- Стиль репозитория: читаемый `cmd` / PowerShell, понятные логи
- Следуйте `.editorconfig` и `.gitattributes`: сохраняйте CRLF для `.cmd` / `.ps1`, LF для YAML и UTF-8 BOM для любых `.ps1`-файлов с не-ASCII текстом (совместимость с Windows PowerShell 5.1)
- Пользовательские строки — через i18n (`lib/i18n-data.ps1`) для `ru` и `en`
- Опциональные WinGet AI-приложения добавляются в `config/optional-apps.list`, а официальные npm CLI без проверенного WinGet-пакета — в `config/optional-cli.list`. Значения по умолчанию добавляются в `config/optional.ini`; отдельный CLI-флаг нужен только там, где он улучшает удобство.
- Не логируйте секреты. Редирект команд, печатающих ключи, в `logs/` — баг
- Без телеметрии и phone-home

## Коммиты

Коротко, в императиве, с упором на **зачем**.

## Лицензия

Внося вклад, вы соглашаетесь с лицензией [MIT](LICENSE).
