# Федерация · примеры gRPC

[Правила](rules.md) · [Расписание](rules.md#планировщик-публикаций) · [Ручная синхронизация](rules.md#ручная-синхронизация) · [Тайм-ауты](rules.md#настройки-времени) · [Подписи](rules.md#что-подписано)

```proto
service Federation {
  rpc OpenGlobalInstance(OpenGlobalInstanceRequest) returns (OpenGlobalInstanceResponse);
  rpc OpenLocalInstance(OpenLocalInstanceRequest) returns (OpenLocalInstanceResponse);
  rpc Exchange(stream FederationMessage) returns (stream FederationMessage);
}
```

| № | Метод gRPC | Транспорт и назначение |
| --- | --- | --- |
| 01 | [OpenGlobalInstance](01-open-global-instance.md) | Unary · A и B проверяют ключи по публичным адресам. |
| 01 | [OpenLocalInstance](01-open-local-instance.md) | Unary · C без публичного URL дважды обращается к B. |
| 02 | [Exchange](02-exchange.md) | Bidirectional Streaming · один поток на пару соседей с взаимным `Trust`. |

| № | Сообщение в `Exchange` | Что смотреть в JSON |
| --- | --- | --- |
| 03 | [GetInstance](03-get-instance.md) | Один обмен в час на пару с взаимным `Trust`. В запросе карточка инициатора, в ответе карточка адресата. |
| 04 | [ListPeers](04-list-peers.md) | [Push](04-list-peers.md#push) и [Pull](04-list-peers.md#pull) · доверенные пиры Global и Local в одном списке. |
| 05 | [ListRepositories](05-list-repositories.md) | [Push](05-list-repositories.md#push) и [Pull](05-list-repositories.md#pull) · публичные репозитории разных платформ в одном списке. |
| 06 | [SearchUsers](06-search-users.md) | Поиск владельца лампы на C. |
| 07 | [SearchUnits](07-search-units.md) | Поиск лампы по владельцу, репозиторию и имени. |
| 08 | [ListUnitIO](08-list-unit-io.md) | Выбор входа лампы. |
| 09 | [NegotiateUnitIOLink](09-negotiate-unit-io-link.md) | Две подписи под одним контрактом `Output → Input`. |
| 10 | [Доставка UnitIO](10-unit-io-delivery.md) | Значение, квитанция, повтор QoS 1 и удалённая связь. |

В 03 и 06–08 можно обращаться к инстансу [через шлюз](rules.md#маршрут-getinstance). В 04–05 списки пиров и публичных репозиториев передаются только прямым соседям, [до 50 записей за раз](rules.md#пагинация-списков).

Буква после номера обозначает вариант шага. Коды и статусы собраны в `Enum`.

[Примеры в JSON](examples/) · [Участники примеров](rules.md#участники-примеров) · [Формат ошибок](rules.md#ошибки) · [Исходный план](../docs/ru/roadmap/federation.md) (пока не синхронизирован)
