# Создание проектов

В текущем каталоге Yazi нажать `gP` (`g`, затем `Shift+p`), выбрать
`r` — Rust, `p` — Python/uv или `c` — C/Makefile, ввести имя и нажать Enter.
Yazi перейдёт в созданную папку. Escape отменяет выбор или ввод.
В русской раскладке: `пЗ`, затем `к`, `з` или `с`.
Работает и в отдельном Yazi, и в Yazi, открытом из Neovim.

Имя: латинская буква в начале, далее буквы, цифры, дефисы или подчёркивания.
Существующие файлы, папки и символические ссылки не перезаписываются.
Проект самостоятельный: родительские Cargo/uv workspaces не изменяются.
Git-репозиторий не создаётся; `.gitignore` добавляется.

- Rust: `cargo init --bin`, `Cargo.toml`, `src/main.rs`, `.gitignore`.
  Запуск: `cargo run`.
- Python: `uv init --app`, `pyproject.toml`, `main.py`, `.python-version`,
  `README.md`, `.gitignore`. Запуск: `uv run main.py`.
  Окружение `.venv` и `uv.lock` создаются uv при первом запуске/синхронизации.
- C: `src/main.c`, `include/`, `Makefile`, `README.md`, `.gitignore`.
  Команды: `make`, `make run`, `make clean`. Файлы сборки находятся в `build/`.
  Поддерживаются дополнительные `src/*.c` и зависимости от заголовков.
  В Neovim доступны существующие действия сборки и запуска через Make.

Требуется `python3`, для Rust — `cargo`, для Python — `uv` и локальный Python.
Генерация Python выполняется без сети и скачивания интерпретатора.
Ошибки показываются уведомлением Yazi; ошибка генератора не создаёт папку проекта.

Установка из dotfiles: `./scripts/install.sh yazi`, затем перезапустить Yazi.
API плагина: <https://yazi-rs.github.io/docs/plugins/utils/>.
