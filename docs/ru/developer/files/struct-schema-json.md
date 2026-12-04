# Переход со schema.json

В Pepeunit 1.5 устройство читало `schema.json`. Для 1.6 используйте [`io_topics.yml`](/developer/files/struct-io-topics-yml). Карта строится по выбранному [манифесту](/developer/files/struct-unit-yml) и загружается отдельно от прошивки.

Обновите код чтения карты, подписки и обработчик команды `IOTopicsUpdate`. [Перенос аппарата с 1.5](/developer/migration-1-6).
