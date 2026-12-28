# OpenGlobalInstance

**Unary** · один вызов проверяет один публичный адрес.

| Этап | Действие | A хранит о B | B хранит об A |
| --- | --- | --- | --- |
| До вызова | A [проверяет URL](rules.md#проверка-адреса) B от владельца или из [ListPeers](04-list-peers.md). | `New` | — |
| 1 | B получает ключ и адрес A. | `New` | `New` |
| 2 | A проверяет подпись B. | `Pending` | `New` |
| [Встречный вызов](rules.md#опрос-пиров) | B повторяет шаги 1–2 по `https://a.example` со свежим `challenge`. | `Pending` | `Pending` |
| При сбое встречного вызова | B ждёт следующей проверки. | `Pending` | `New` |
| Решение A | Владелец A разрешает обмен. | `Trust` | `Pending` |
| Решение B | Владелец B разрешает [Exchange](02-exchange.md). | `Trust` | `Trust` |

## 1. Instance A → Instance B · Запрос

```json
{
  "url": "https://a.example",
  "challenge": "DoHvzuBmJrB+RoyYRIlH0z8VQXSli+F3AHXECbVAuQQ=",
  "supported_protocol_versions": ["V1", "V1.1"],
  "deprecated_protocol_versions": [],
  "public_key": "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"
}
```

| Инстанс | RAM | База данных |
| --- | --- | --- |
| Instance A | До [тайм-аута](rules.md#grpc_timeout) хранит URL, запрос с `challenge` и время отправки. Отпечаток из списка пиров остаётся у A. | Для нового пира создаёт строку `peers` с `uuid`, `create_datetime`, `url` и `trust_status = New`. Отмечает `last_attempt_datetime`. |
| Instance B | Проверяет лимиты, блокировки и адрес A. | Для нового адреса сохраняет `New` с непроверенными ключом и версиями A. |

## 2. Instance B → Instance A · Ответ

```json
{
  "url": "https://b.example",
  "supported_protocol_versions": ["V1"],
  "deprecated_protocol_versions": [],
  "public_key": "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",
  "signature": "WcRL62ddHhir45xXhkj8i13deDMv6p573m0ylWD6s1xbPmJsOrjcKh/0z77bkKB5u5OaV0j1JEIup5BeJ1V3k4E4YkjlWiaSU205yhxp045IX3RKvwotwRMgdwVDpuujLo9HSLWU1llVsvFcaul5W4icbwcoMOE3WzLosjKiZlS65kZQ1hov5I2AvJIChr7RuQIRDOi+io67OV8ZPoGbNnl+JvkH6r84DB8yLdl2cjXrNPkfXsEvFyU3ZYHipF0o6uqb/e3ItfZ8ClFP+phoNtJTHrzDrBw2AtMlZA9TYljm/bojiFxhe19pFbi2lLi5IN/LYu5rxDPOoauMrcV0bwVnm8y1XwBKAYQ1ddh2bG7sflOWWbc8Oy4omN/9PBXEGtL4t4H7ChJpBm4ChjTvgP8kT18x/Wbj5T+/Xn9f5S5wVSyYeMVIp/CAKwfeRebH4aR8qYqPJejZYMNx9BcFqaUX6giar+wt7OMY9hUvK/N7ilGOemhHlrRwrCtAmBXKGPEVGdpyxle3geid96/pJ/MFh+IfnICqkyE/1H5CbykJ0dtHO9WSMcHYH3q2zTiHKbZPlwrw7bPC4P2xL00Na0miMMSNRZ96Fj00+aUU13GvyIArAHOI63Qpc/RDq4XJtCcywCh5kFaGguKvSgPhMIKg5D+K3NMjtBGJNCHXTP2kGmn40xhnvcy1H6rMKn/rFAgRj8Mt7jhK01puox71sVjVnGYluJlgMkXEdJQqe6I8JT0oBmsyM5PNoPhXOe6o3+r7ARBIcQlF63dP04wV7xw6vOoaidtB8YH1ZmR9+APfOex4VhasMhzvqnnzF+DnliRIr2N0fdO6TFYXbO8u5AAXSJLS3AJhPYi8v/oG+2sKeWLZeH3UAX5xoJVV4toRwrxjrvMQm0ckZIBP3JTCKhLzEeFtUeq6z7P/3XREk4vs8UQ3mnkAaK8Huib7nUEEXw2K91Qq9usDI8giRRU7xLesRqyj7V+ATD4YE7DS+lk9MFGYNhdySHoTztkalJyDtI0gxyTJ4u+KPy1IXr4FopKdyQIYeHR6ADHwdwZ30b6pbh9X6iETkq4NVtgbOmry0oHOuo32Bi7iZgihJMcayz3SLYVe9RbWJL9Se2pK/4HgC9+pTfipLpO2A4bfrxxDdt/OWSmYzDqyeA2iCwWgerwLrRLLVgWup77g8DmJKPuB4/1bQirbfdFkJXOmycJrIFAF7WEQTX3pLiOMGf/tF0N7gc8yrET3zWuUiEJ9GHkBad77OWmABFOP8vek3GQDBvb5MZs9cPcVaYDB+wEQadmYT6m3HOocoIGq4EWUsEq8MPg1t9ruYTWWjNGtVFJwXFrOXmR+No8noOFKviKW7iAHfKFQ0Si6wb/j9vRZBx2506p51w328V7FYuFP/z1ngRaWbIIV58bhvxOGxhMAO7BFP41aC68Mbf5BQ5Wk1ZuLMgf+svje1k7LO1aJNBLNMz2M+FOPBRPM+k7aVbWltGBwBHVxowhKbvU/fJMO+pCA5DMMLnSsJN1CL7pj9t5To7E5JeZ8FwAJJeqiPUo04mB8zhVqkENb7I3lmJNnoCbRhLjDpvT7Rs4zTxAzdhFEQ5EBX2abNesSohZGa17i0ftXDzeAAC/E4OgJx4bpuYy6fhNR2NMQjvVbgCrZt2u+tnhV8UzNLMSR8AOUhrOW6vKzDFxbdA1BZhhZ0MaE3jrcCrq3BAL65v0d3eD5rogDB2WGx2MkSFoSOZjmUv8bXL9gqfHB/6JxQ5jCgrxd974b2zFHQvyIsz8+D8xHFl5qwXxWDswGzY0UpUj4nS1D/EyXqvhj71v+XnOBZmpVWIX7gtP9XXLIwGcXAvm0fZjAwGcOCYiqSCfh8JoUsZ01JrMXDVSXhnfEuultWUV3MehmYZS4G33rrL8J+RroF+qGlnqrT3WVmwcmdiceVIZIBPmCPmPEIvy0NenazaVxkIIBSTQTUVQ7nFxe2eUkKbDLOn6+8KVFOP8t0sNB5ZOeW9+X7eoaZIVXx2q7ehiEJYjrrFYGpcX7i29dpPkVpkCRApABf3xkZ/LE8+gDE+LIdBv4bMENGKr2lfFw9JEX9M+8uDOVPZATFnLfc/nFUELcLynqt0gkH1VeElazVWbxqA4u2TbP0apAw0A26z+GRRFzjWMsN8qhm+mZxNjaoItY/0iDAXTeS/Vv8UgYa7Gemjyc0Jr85A+bJNXOnVDKQm/cFB4Z1lrYF3ETAMDNxpo9qt1/p4ZqzO6+BSBgc6FVbd9L5UsRRTlVAtKQ2wDkL88TB7k8ylRagVeJNhlhzN2UOPDsvrWQAzLp4hByu3l7hx4c2gyIx4Y5qPulSBoHB4t9gpPOQGZsjMGn+Cux8TJve5e7OJqVUdMHG5DZEq4h9K7FIURAYdpcz/VElEcyVYtmcyK2/OvsyEQdZ2d0rIplAN21FOT3tLxtTEjdrIz0Rrl03p8Q9msEuiDLDinwwp/32u4w1z4lgHEe2blfwLEl74NJS6yxDYE/Er79apFThWvec5tcP/sL6KZfWw45JudPLml7nJaL+CTay3XuXt6MQFMFqj2nkv4Or2p+aAVu4m1M3/h0e67ptDp9Nf2XwJ+Hh8M/CFA0ats4Ct31BfBW5U4lY/f5VjsXihUERh7zL5MjjmRhlUbZzMz/bGeGDVlp+R2zZhxecyeJv++vLn11mL9Gfp7veGX/hccA+BvSDEdu3s8J9rLVAQyfMCSLwQwIcR126Q2aafz57wLIDC6srjzdQAlUdmt6wtk34Qfq52gScIrakRwQHl8mnLv/wGxImZG8cOP42b9l+xQW1ldB2fBcTVox8gLmeP8qJQSwmaLjSViUadZWxLykXCyZ/ZCOvJEddUrMVez8YYHwzKMO0VliCl2JJrMhLgnSTce+emRKBSLPJREuqcqIaxsWFpblhXhsQU8gTEKiTUs6iEMUq3YB42LUc/wFIfslnq4CeBTefRCPPoafPxSwQ5OfY0NpmouMAc+f6KvpQED9x2rPS4agXz1ts1otViCbOSE//MOvSxjeISfK3Yt1pb3uIDx+Miwwl+GK1Ewdt2w8ykaoocyhSfe7qimwAd33CYVNsSuc7gLK3bcEjSpGWRIn0pTVXlPROkljdoNF/49MG5dzudj2IMzF5iyui8PmN/Du33Lo700KofFKLpTrkr1rzHTAmExFXV8xm/GjvNfhp82f3d6dt9S84ZXvRvkU3l3WOsQa4Gf2HQL7bl2WGcWaBBOd1rtkUQNrbsyecYBaWpop+eA1sPd1zQyGDSwsx70r1DkyWqCc4XDP/UC4M6dusETXbLRyiizK2ckY1B52rlYXwIzJlC7TygYeCQ8IWqmfzlDLOw7PJ2oHJ3miF0X4CRD2g8CrBuntTjnvNsBizO31zdiI2pjRn6MqX94HN7N8RSPupNKsa/bKl2J5AETHcn+MowGmkcrjGnnXZgDdrKnn9+278mWB/NM3562BbwDfXuX8T2OyWJfx+Fr44e1EgN1HdOMBkk1eaFzNCCuO32HEpwEiJ5PO7s28OVF5jfhLjVCiGNha56scx0zQqzpPLjG6m+67i4TX7yp33bEyla5ut8Jcmabmb/sm7CXMMCP8PcbYJDenjXCU9OtK/sr5sNdFk7tNXdn5yfRBp0pUsl2WcOxGvrcvIK9GHyCuHXRPpD+SLGq8foYUKZj1OIKEP0Jg+5abTvqRCEwaIHdT5m03bjTqAW7qBdFPlvPS9kkCzN2dCfVHl3I46xrTkRZZpUdsjLcWNBn7tSlv1FycPoBcTaOA9UHl9lidZi0pZiZnyXfK0x0h5pEDInijPtUS11MQHSjIDxSsAmZ9IsSgR5THp9G8Uyv2HNqRthsbAu3RQjpEXm1Pv5xpvqxwoSzTC2eZdcsN6dpHrsWH1ObYU4KU4mQdgquulm8eWMV0g4R6evv5KzKQgHJNK/Vd7iW4GHoo4qYmoiZ5n0oUZ5sBfURxN47sUH1dWmwWOAZudetoV7lS9LCIt3x+OhSKLv8wviCd4hSRhjYivxN+lXBWsENHmCZlSVXGdkAarpgugoc/C7P23SxB5FYHuBomX3i/JiI26SmBoWAAS5pjAa3yz1F7/1aGPPhfs9R3MkJz99rqbLJbjw5MtgcF0x+tYndk2OR1lbLEcHld89ROqHnXnTPkQ+wJF+wya9yj/G+SCIhMuRkxZC8j83l/1HkRa0VEH2Fg8FuxI70+0+81l8TS5fqGsjFvCb/p/2P0av3k0yGEcyaVbIAesmjGCkXRzOilFpF8wPRHXuPK2roMJpl2wWfM9RChWIs7n2XRAHn5r5kcWbwzpcWmX/6q64k4ZT6vZKeNROlO2xypgPt85A/RvN4ad6cAqEwfL+OJm7+3ZwevZVSS9PAGoMV8K3t+ngJvrgdKQkUJSP6jchuyzxXjQu+zFRn+UBXGXZb65J0KQhD/EZSeScHRoI8foiIcNNEA9eRhRxp9CyI51PaQKmWGWyIwOcJUj1p9lKILiU29va8S2QTJTufIwoc0WHDzYNWEps5K47UbssZvVHoIPuLid07SUMKkehKBza52mK+9tljCTVB8V2k19nwhEFJ08rUN2inQAMN81/Z4Ef8EnzA1RxBjE2aOhBmtQEZN4t0R41vX5o2sj1AuYpUplu0Xy9tnjrv0TiFLSWZ1hF7zlmeVVwW2F/1EyM882xQOWd0GgpObqrW0Hzcy3rd2vYsHGStkQgRejKDGvbl5MxMOGBc3xPlIj7C3xTMvMsnPUWlZyuNiPvinC+0bjBOAcbR942OF9Oq29x3pW77u6nQC7O094wzG3Ue1U68VtZM7zb+80Z3D1oKXIsds0dO5jCyJaNwnxpxpE9nOBLHxul81vhTyjzD93UaRro1gOZC0g8wlIhQQKOdKdplNKDcLZMMkzMhgvOOr9UtPUCIFwCtr3hSRZtSYOaO72B5i/kTFIjRQWIzviyKWLkG5SDKclysRBhoYFl60ZjxoFFN4RO7nOtgAEX9Kh5CNaibJ7+9c2q7afHVtee7d3qT7e10JDJSOJEuV/bmtGEuoCc9UFW1zPmooSDF326W4wGCWy8O6N6772YtD3j6OHvkVkBrBqvPRo9BsyIu7kwxnscIJweRnwzuqDpQU4FEdZor44GAdLhxNGPoHM4T3pwiHSocP9P2QzD91H6VcuuxWd9G8EYVyx1EQvaiSv58B9XlCIufhDgcaBuzFdD8E9tknQtl3mTBCn4KZJPOKPrPv9KHfGENcOmivavFst6W76SCSRLPHk/XgyvvrbuyD5ieF5a+rmADFOHITh2/xH+ADIGULF8SIx7X/gafRrQ/EhPddIFSEB7Cr9uA1XsbBoZ1BzjcmL9N9tgynW+C9/rycJyGjJaCfPHsEbmnRmSctMXQdQNlcDF0PGztTBkgWN2g7h1ZxBoVNj9+W6JmH6ezaJrxqHD5MchjcDYPfNzhmWplOKcl0SJCCeeeePNoq+AaoojY3aoukdG/i41fbA3dcPUhHTHUeh9Yt7N0Y/scgqYZLxqXcLOL77Aew62T2k2aqHnudpexCnNeXK4yLzOI0W/Y+vyyZ6kpBeoYxrnejhPCfrEO2lTJyoMzB+sKvyG8rjQZTHZdXXbUChmYmD/F22829C4fROUx8a0Bbut9zcadoKtsloMtZXVvYbOjrc5Oxu90m+FyN5/LgrwpyEI3mO6PuyOzWS+mTmNiBNzSZqf69Ug63pnj+xbHz3qB6aU0c9L7vpl0hOPWRg8WcBTh2ViIQL0Zu8ssQkLmkAb1waQs8olEWfwH14oqjlAU8WdVzSItzHRwi90WxyUXhbVmT0Lxy9lWF3dFbm4iGgE4SaRTDjxQyvrR/HNq7eutz4NRunMU2cZ9wFpNO4X4A+Ojog0qL70U+BVp1FkOkeRih3wPXDyawMwvX1q9fOv8OgP1llGg0aHjESooOwoYkoG+hZvqkJr8U3rBc8MeCTZGWEipYti3tre7RJh9mRF40X1quolFSESAf5nzydDbGh5hgDxeC+NjHhsJ9fTHeaFJCTh9z2yeUGdqTAqLOMflMHNI9s83de2UIsE6wiWEiWmtwlNPeMYKJlaG9wd/1BFuK0tXm/B0pTcfR6vRQb46Snbg+ZG+v1eEHDSAqRlxyeyAoO1+JzuztAAAAAAAAAAAAAAAAAAAAAAAHEBceJCoyOg=="
}
```

| Инстанс | RAM | База данных |
| --- | --- | --- |
| Instance B | [Подписывает](rules.md#что-подписано) запрос и ответ. Ставит новый адрес A в очередь на встречную проверку. | До проверки сохраняет прежний статус A. |
| Instance A | Сверяет URL, ключ, версии и подпись по своему `challenge`. Освобождает запрос. | Меняет `New` на `Pending`. |

### Запись B в `peers` на Instance A

| Поля | После шага 2 |
| --- | --- |
| `public_key`, `instance_key_hash` | Ключ B и SHA-256 его байтов. |
| `url` | `https://b.example` |
| `supported_protocol_versions`, `deprecated_protocol_versions` | `["V1"]` и `[]`. Выбор версии при запуске `Exchange`. |
| `last_collection_status`, `last_collection_error` | `Success` и `null`. |
| `last_success_datetime`, `last_ping`, `consecutive_success_count` | Время ответа, задержка в мс и число успехов подряд. |
| `uuid`, `create_datetime` | Без изменений. |

## 2а. Instance B → Instance A · Федерация отключена

```json
{
  "error": "FederationDisabled"
}
```

| Инстанс | RAM | База данных |
| --- | --- | --- |
| Instance B | Не выдаёт ключ. | — |
| Instance A | Освобождает запрос с `challenge`. | Записывает `Error` и `FederationDisabled`. |

## 2б. Instance B → Instance A · Превышен лимит

```json
{
  "error": "PeerRateLimitExceeded"
}
```

| Инстанс | RAM | База данных |
| --- | --- | --- |
| Instance B | Не выдаёт ключ. | — |
| Instance A | Освобождает запрос с `challenge`. | Записывает `Error` и `PeerRateLimitExceeded`. |

## 2в. Instance B → Instance A · Нет ключа по отпечатку

```json
{
  "error": "InstanceKeyRequired"
}
```

| Инстанс | RAM | База данных |
| --- | --- | --- |
| Instance B | Отклоняет запрос с одним отпечатком A. | Не находит ключ A. |
| Instance A | Освобождает запрос с `challenge`. | Записывает `Error` и `InstanceKeyRequired`. |

## Enum

| `trust_status` | Состояние |
| --- | --- |
| `New` | Ключ не проверен. |
| `Pending` | Ключ проверен, нужно [решение владельца](rules.md#проверка-владельцем). |
| `Trust` | Местное разрешение. Для обмена нужно взаимное. |
| `Blocked` | Бессрочный запрет до решения `Owner`. Пир исключён из опроса и списка доверенных пиров, прежний результат сохранён. |

| `last_collection_status` | Результат проверки |
| --- | --- |
| `null` | Результата ещё нет. |
| `Success` | Ключ подтверждён. При `Trust` получена проверенная карточка. |
| `Timeout` | Истёк `grpc_timeout`. Удалить `challenge`, игнорировать поздний ответ. |
| `Error` | Отказ или [сбой](rules.md#опрос-пиров). Причина в `last_collection_error`. Доверие и время успеха сохраняются. |

| Ошибка | Когда возникает | Последствие |
| --- | --- | --- |
| `FederationDisabled` | Федерация отключена. | Ждать следующего опроса. |
| `PeerRateLimitExceeded` | Исчерпан лимит заявок или проверок. | Ждать следующего опроса. |
| `InstanceKeyRequired` | Получатель не нашёл ключ по отпечатку. | Передать полный ключ при следующей проверке. |
| `PERMISSION_DENIED` | Распознан заблокированный пир. | Отказать без ключа и встречного вызова. |
| `RequestTimeout` | Нет ответа в срок. | Записать `Timeout`. |
| `StreamClosed` | Обрыв до ответа. | Записать `Error`, сохранить ключ. |
| `InvalidPeerUrl` | Rust отклонил URL или адрес ответа отличается. | Отклонить путь. |
| `InvalidSignature` | Ответ изменён или подписан для другого `challenge`. | Отклонить ответ. |
| `PeerKeyMismatch` | Не совпал ключ или ожидаемый отпечаток. | Сохранить ключ, уведомить `Owner`. |
| `InvalidProtocolVersions` | Список поддержки пуст или в нём нет устаревающей версии. | Отклонить ответ. |

| Причина блокировки | Значение |
| --- | --- |
| `ExcessiveLoad` | Перегрузка. |
| `AbnormalTraffic` | Аномальный трафик. |
| `SuspectedFraud` | Подозрение на обман. |
| `Other` | Другая причина. |
