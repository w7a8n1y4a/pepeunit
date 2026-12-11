# Alloy

Контейнер `alloy` передаёт журналы Docker из проекта Compose в [Loki](/deployment/dependencies/loki). Конфигурация находится в `data/alloy/config.alloy`. Метка `job` содержит имя контейнера, а `app="backend"` выделяет журналы сервера для группировки при поиске и ежедневной сводки об ошибках. Метка `pepeunit_stack="true"` ограничивает поиск по журналам Docker сервисами Pepeunit. В томе `alloy_data` хранятся позиции чтения.
