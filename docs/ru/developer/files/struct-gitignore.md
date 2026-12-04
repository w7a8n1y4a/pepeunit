# .gitignore

Храните в Git исходники и [`unit.yml`](/developer/files/struct-unit-yml). Добавьте в `.gitignore` окружение с токеном, локальные файлы проекта и кэш карты топиков.

## Пример

```gitignore
.env
io_topics.yml
.venv/
.idea/
tmp/
```

Список файлов, которые с сервера попадут на устройство, настраивается через [`.pepeignore`](/developer/files/struct-pepeignore).
