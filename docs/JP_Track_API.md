# JP Track — неофициальный клиент Jańa Post для iPhone 4/4S/5/5C

Скопируй весь этот файл в Claude Code как задание.

## Задача

Сделать нативное iOS-приложение «JP Track» (своё название, своя иконка, без логотипа и фирменного стиля Jańa Post), которое показывает мои посылки Jańa Post по статусам.

- Objective-C, UIKit, NSURLSession, без сторонних библиотек
- Архитектуры armv7 + armv7s, deployment target iOS 7.0 (должно работать на iOS 7–10)
- Портретная ориентация
- Сборка через Theos, фейковая подпись `ldid -S`, на выходе IPA (`Payload/JPTrack.app`)
- Устройство с джейлбрейком и AppSync Unified; корневой сертификат ISRG Root X1 установлен

## API (получено из трафика официального приложения)

Base URL: `https://api2.janapost.kz`

### Обязательные заголовки для каждого запроса

```
Content-Type: application/json;charset=UTF-8
Accept: */*
Authorization: Bearer <TOKEN>
appinfo: apple
appsys: ios
appversion: 4.0.51
appbuildnumber: 1047
App-Name: Microapp
Request-Type: mobile-ios
X-Country: KZ
lang: ru
```

### Список посылок по статусу

`POST /service/client/v1/order/page-by-status`

Тело запроса:

```json
{
  "status": "WAY",
  "length": 30,
  "start": 0,
  "filter": {},
  "sortList": [{ "name": "createTime", "orderBy": "DESC" }]
}
```

Пагинация: `start` — смещение (0, 30, 60, …), `length` — размер страницы. Всего записей — `data.recordCount`.

Коды статусов (порядок вкладок как в официальном приложении):

| status        | название (из ответа `customInfo.statusName`) |
|---------------|----------------------------------------------|
| `WAIT`        | В ожидании |
| `WAREHOUSE`   | На складе |
| `WAY`         | В пути |
| `SORT_CENTER` | Сортировка |
| `SEND_BRANCH` | Доставляется |
| `IN_BRANCH`   | Отделение |
| `ON_COURIER`  | У курьера |
| `RECEVIED`    | Получен |

Внимание: `RECEVIED` — именно с такой опечаткой, так шлёт сервер.

Пример ответа (сокращён):

```json
{
  "status": 0,
  "message": "OK",
  "data": {
    "recordCount": 1,
    "customInfo": {
      "statusName": "В пути",
      "unpaidOrderCount": 1,
      "totalUnpaidOrderPrice": "1.3770",
      "canAdd": false
    },
    "rows": [
      {
        "id": "00000000-0000-0000-0000-000000000000",
        "mailNo": "12345678901234",
        "status": "EXPORTED",
        "weight": "0.2180",
        "srcCountry": "CN",
        "roadType": "Auto",
        "createTime": 1796270820247,
        "stationInfo": { "stationCode": "JP12", "stationType": "NORMAL" },
        "price": {
          "status": "NOT_PAID",
          "unpaidAdditionalTotal": "639.0657",
          "unpaidAdditionalTotalCurrency": "KZT",
          "totalAmountUsd": "1.3770"
        }
      }
    ]
  }
}
```

- `status` в корне: `0` = успех. Иначе показать `message`.
- `createTime` — миллисекунды Unix.
- `status` внутри строки — внутренний статус посылки (`EXPORTED`, `DELIVERED`, …), показывать мелким текстом.
- HTTP 401 или ошибка авторизации → токен истёк → вернуть на экран входа.

## Вход по номеру телефона

Эндпоинты входа извлечены из кода официального приложения (Flutter, `libapp.so`). Все на той же базе `https://api2.janapost.kz` с теми же заголовками, что и выше (`appinfo: apple`, `appsys: ios`, `appversion: 4.0.51`, `appbuildnumber: 1047`, `App-Name: Microapp`, `Request-Type: mobile-ios`, `X-Country: KZ`, `lang: ru`, `Content-Type: application/json;charset=UTF-8`). До входа заголовка `Authorization` нет.

Приложение поддерживает вход кодом (sms / whatsapp / call) и по паролю. Нам нужен вход кодом.

### 1. Запрос кода

`POST /service/client/auth/get_sms`

Код приходит в WhatsApp. Тип доставки передаётся в теле (значения из кода: `sms`, `whatsapp`, `call`, `password`).

### 2. Вход по коду → токен

`POST /service/client/auth/loginbysms`

В ответе — токен (JWT), его сохранить в Keychain и подставлять в `Authorization: Bearer <token>` во все последующие запросы.

### 3. Обновление / прочее

- `POST /service/client/auth/refresh_token` — обновление токена.
- `POST /service/client/auth/login` — вход по паролю.
- `POST /service/client/auth/config` (тело `{"type":"mobile"}`) — проверка токена / настройки аккаунта.
- `POST /service/client/auth/get_client_info` — данные профиля.

### Поля тела (имена полей — из кода приложения)

Точная структура JSON в коде не видна напрямую, поэтому используй эти имена полей и уточни по ответу сервера (он вернёт понятную ошибку, если поле названо не так):

- `get_sms`: `phone` (номер), `phoneCode` или `countryCode` (код страны, напр. `+7` / `7` / `KZ`), `type` (`whatsapp`).
- `loginbysms`: `phone`, `code` (или `verify_code`), `deviceId`, опционально `fcmToken`.
- `login`: `phone`, `password`, `deviceId`.
- `refresh_token`: `refreshToken` (или `refresh_token`).

`deviceId` — любой постоянный идентификатор, сгенерируй UUID один раз и храни в Keychain.

### Экран входа

1. Поле «Номер телефона» (+7…), кнопка «Получить код».
2. По нажатию → `get_sms`. Показать, что код отправлен в WhatsApp.
3. Поле для кода (4–6 цифр), кнопка «Войти».
4. По нажатию → `loginbysms`. При успехе сохранить токен в Keychain и перейти на главный экран.
5. Кнопка «Выйти» — удалить токен из Keychain.
6. Если сервер вернул ошибку — показать `message` из ответа.

Номер, код, пароль и токен отправлять только на `api2.janapost.kz` и никогда не писать в логи.

Запасной вариант вместо экрана входа (если с полями входа возникнут сложности): поле для ручной вставки токена. Токен — JWT, в payload есть `exp` (секунды Unix), срок жизни ≈ 8 дней; можно показывать дату истечения.

## Экраны

1. **Вход** — как описано выше.
2. **Главный** — сверху горизонтально прокручиваемые вкладки 8 статусов, ниже список посылок выбранного статуса. В каждой ячейке: трек-код (`mailNo`) крупно, дата (`createTime`), вес, пункт (`stationInfo.stationCode`), сумма к оплате в ₸, если `price.status == NOT_PAID`. Pull-to-refresh (UIRefreshControl). Подгрузка следующей страницы при прокрутке до конца. Пустой список → «Нет посылок».
3. **Карточка посылки** — все поля, трек-код копируется долгим нажатием.

## Порядок работы

Шаг 1 (проверка связи): приложение с полем ввода номера и кнопкой, которая делает `get_sms`, затем поле кода и кнопка `loginbysms`, и после входа один запрос `page-by-status` со статусом `WAY`. На каждом шаге выводи на экран сырой ответ сервера (status, message, тело). Собрать IPA. Я проверю на iPhone 5C (iOS 10): придёт ли код, пройдёт ли вход, покажется ли посылка. По тексту ошибок уточним имена полей.

Шаг 2 и дальше — полное приложение по описанию выше (8 вкладок, карточка посылки, pull-to-refresh, Keychain).
