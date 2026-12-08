# Jana 4S

Неофициальный клиент Jańa Post (трекер посылок) для iPhone 4/4S/5/5C, iOS 6.0 – 10.3.4.
Своё название и иконка («JAŃA 4S.67»), логотипа Jańa Post в приложении нет.
Задание владельца: `docs/Jana4S_full_spec.md` (экраны, дизайн) + `docs/JP_Track_API.md` (API, вход).

## Сборка

Тот же тулчейн, что у WA4s.67 (`C:\Users\пк\Desktop\WA4s.67\CLAUDE.md`): WSL2 Ubuntu-24.04,
Theos `/opt/theos`, SDK 9.3, `TARGET iphone:clang:9.3:6.0`, armv7 + armv7s, ARC,
`-fno-objc-exceptions -fno-exceptions` (без @try/@catch). Собирать копию в
`/root/build/jana4s` (rsync), не на /mnt/c. IPA: `scripts/build-ipa.sh` → `build/Jana4S-<ver>.ipa`.
Если WSL висит (`wsl -d Ubuntu-24.04` не стартует) — `wsl --shutdown` (останавливает и
Docker Desktop: спрашивать владельца).

## Сеть

- База `https://api2.janapost.kz`, все запросы POST JSON с заголовками официального
  приложения (`JPAPI.m`). `NSURLConnection` (не NSURLSession: его нет в iOS 6).
- Сервер умеет только TLS 1.2/1.3 с AES-GCM, сертификат Let's Encrypt (ISRG Root X1).
  iOS 6–8 системно GCM не умеют — **на устройствах владельца стоит джейлбрейк-твик,
  добавляющий современный TLS в системный HTTPS; mbedTLS не встраивать (решение
  владельца 2026-12-06)**. ISRG Root X1 установлен на устройствах.
- Вход: `service/client/auth/get_sms` {phone, type:"whatsapp"} →
  `service/client/auth/loginbysms` {phone, verify_code, deviceId}. Проверено пустыми
  запросами: сервер требует именно `phone` и `verify_code`. Формат номера сервер не
  раскрывает («Phone format is invalid») — приложение перебирает `77011234567`,
  `+77011234567`, `7011234567`, `87011234567` и запоминает подошедший. Токен (JWT)
  ищется в ответе по ключу с «token», хранится в Keychain; в окне «ответ сервера» JWT
  маскируется. Auth-эндпоинты отвечают `result_code/result_msg`, остальные `status/message`.
- Список посылок: `service/client/v1/order/page-by-status` (см. API.md), счётчики
  статусов = `recordCount` при length 1.
- Форма `get_client_info`/`v1/home` неизвестна: ID (`JP\d+`), китайский адрес (строка
  с иероглифами) и телефон склада (`1\d{10}` рядом) ищутся эвристикой (`JPAccount`).

## Код

`JPStyle` — рисованный стиль iOS 6 (лён, глянцевые кнопки, карточки, пилюли, навбар,
шеврон «Back»); `JPUI` — базовый экран, меню-карточки `JPMenuView`, нижний лист-выбор;
`JPLoginController`; `JPTabController` (5 вкладок, круглая зелёная центральная);
`JPOrderController` (+ список и карточка посылки); `JPScreens` (Home, Profile, Settings,
Contacts, Messages, карта MapKit, общий список с сервера); `JPStrings` (en/ru полностью,
kk/ky/tg/mn → русский, zh/uz → английский; язык шлётся в заголовке `lang`).

## Приватность

Номер, код, токен уходят только на api2.janapost.kz и не логируются. Репозиторий
GitHub — приватный; в Cydia-репо (iphone4s6767.github.io) не выкладывать без просьбы.

## 0.2.0 (2026-12-08, по скриншотам владельца)

- Вылет из аккаунта после закрытия приложения: ldid без entitlements → iOS 10 не даёт
  Keychain. Теперь подпись с `entitlements.plist` (keychain-access-groups) и токен
  дублируется в файл Library/.jp-token. Сессию завершают только 401/-2 от
  page-by-status и auth/config (не любые эндпоинты).
- Языки: `Resources/lang_<код>.json`, все 8 языков, одинаковый набор ключей (проверять
  скриптом сравнения ключей при добавлении строк).
- Иконки — картинки, вырезанные из макетов владельца (`Resources/<имя>@2x.png`:
  tab_*, st_*, pr_*, se_*, ct_*, so_*, mp_*, hm_*, ms_*, pi_* — pi_* из скриншотов
  официального приложения). Эмодзи как иконки не использовать (владелец против).
- Недокументированные эндпоинты (история посылки, заметки, сообщения, уроки, FAQ,
  пароль, промокод) — `-[JPAPI tryRequests:]` перебирает варианты путей/полей.
  Настройки → «Журнал сервера» показывает последние ответы (токен скрыт): владелец
  присылает его текст, по нему подгоняются парсеры.
- 4S AI Chat (Сообщения → Поддержка 24/7): Google Gemini `gemini-flash-latest`, ключ
  вводит владелец (кнопка «AI ⚙»), хранится только на телефоне; в промпте — описание
  сервиса и текущие посылки. Ключ в репозиторий не класть.
