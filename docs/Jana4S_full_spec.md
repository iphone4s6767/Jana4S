# Jana 4S — полное приложение-клиент Jańa Post для старых iPhone

Это задание для Claude Code. Используй его ВМЕСТЕ с файлом `JP_Track_API.md` (там детали API и входа). Этот файл описывает дизайн, экраны и порядок сборки всего приложения.

## Общее

- **Название приложения:** Jana 4S
- **Иконка:** файл иконки прилагаю отдельно (положи в проект как `icon.png`, 1024×1024, и сгенерируй все размеры для iOS). Это моя иконка, не бренд оригинала.
- **Устройства:** iPhone 4 / 4S / 5 / 5C и новее, iOS 6.0 – 10.3.4.
- **Технологии:** Objective-C + UIKit, NSURLSession, armv7 + armv7s (без arm64), deployment target iOS 6.0. Никакого Flutter, Metal, SwiftUI, SPM, CocoaPods с новыми зависимостями. Карта — Apple MapKit (работает на iOS 6–10), НЕ 2GIS.
- **Ориентация:** портрет.
- **Сборка:** Theos, подпись `ldid -S`, на выходе IPA (`Payload/Jana4S.app`). Джейлбрейк + AppSync.
- **Сервер и заголовки:** см. `JP_Track_API.md`. База `https://api2.janapost.kz`, заголовки `appinfo: apple`, `appsys: ios`, `appversion: 4.0.51`, `appbuildnumber: 1047`, `App-Name: Microapp`, `Request-Type: mobile-ios`, `X-Country: KZ`, `lang: ru`, после входа `Authorization: Bearer <token>`.

## Дизайн-система — СКЕВОМОРФИЗМ в стиле iOS 6 (строго по приложённым макетам)

Дизайн делать НЕ плоский. Нужен объёмный, «глянцевый» стиль iOS 6 (как на приложённых картинках-макетах), чтобы органично смотреться на iPhone 4S и старых iOS:

- **Фон экранов:** текстура «linen»/тканевый или шлифованный металл, серо-голубых тонов (как на макетах), а не плоская заливка.
- **Навигационная панель сверху:** объёмная, с градиентом (синевато-серая у внутренних экранов, как в iOS 6), заголовок белый с тенью. Кнопка «Back» — классическая стрелка-«шеврон» iOS 6.
- **Карточки/ячейки:** белые с лёгким вертикальным градиентом, скруглённые, с тонкой рамкой и мягкой тенью (эффект «выпуклости»).
- **Главный цвет — брендовый зелёный:** примерно `#1FA24C` (точный бери из приложённой иконки).
- **Кнопки:** объёмные, глянцевые, с бликом сверху и градиентом. Главные зелёные («Pay», «Select») — ярко-зелёный глянец. Синие кнопки («Copy all», «Route») — как в iOS 6. Высота ~50–56 pt, скругление ~10–12 pt.
- **Переключатель Receive/Send** и язык/страна — в стиле iOS 6 segmented/дропдаун с градиентом.
- **Шрифт:** системный Helvetica Neue (iOS 6), заголовки жирные с лёгкой тенью.
- **Бейджи:** «Unpaid» — красная глянцевая «пилюля» с белым текстом; «Paid …» и счётчики («139», «On road 1») — зелёная глянцевая пилюля.
- **Нижняя панель (Tab Bar):** тёмная, 5 вкладок — Home, Order, Pickup (по центру крупная объёмная зелёная круглая кнопка со значком сканера), Message, Profile. Иконки объёмные; активная подсвечена (голубое свечение, как в iOS 6).
- **Иконки разделов:** объёмные, цветные (дом, коробка, грузовик, здание и т.д.) — как на макетах Order и Profile, не тонкие линии.
- **Соцсети в профиле/контактах:** объёмные иконки Instagram, TikTok, YouTube, Telegram.

Ориентируйся на приложённые макеты попиксельно: экран входа, выбор языка/страны, Home, Order, статус On road, Received, Message, Profile, Settings, Contact information, карта отделения.

## Экраны и привязка к API

Ниже каждый экран и какой эндпоинт его наполняет. Все POST, тело JSON. Имена полей в теле бери из `JP_Track_API.md`; где не уверен — сначала выведи сырой ответ сервера и подгони.

### 1. Экран входа (как в оригинале)
- Логотип сверху, справа переключатель языка.
- Заголовок «Welcome» / «Добро пожаловать», подпись «Enter your phone number».
- Поле номера: слева кнопка страны (флаг + код, по умолчанию `+7 Қазақстан`), справа ввод номера. Код страны по нажатию открывает список (KZ +7, KG +996, UZ +998, TJ +992, MN +976).
- Чекбокс согласия с условиями.
- Кнопка «Получить код» → `service/client/auth/get_sms`.
- Экран кода: 6 ячеек ввода, «Код отправлен на +7… через WhatsApp или SMS», таймер «Resend code in 00:58», по вводу → `service/client/auth/loginbysms` → токен в Keychain.

### 2. Home (главная)
Эндпоинт: `service/client/v1/home` (или `v2/home`) + `service/client/auth/get_client_info`.
- Верх: логотип, по центру селектор отделения (Branch), справа пилюля баланса кошелька.
- Баннер «Delivery made simple / You order, we deliver!».
- Карточка **Warehouse** (китайский адрес склада): Your ID (`JPxxxxxxx`), Phone, Address + кнопка «Copy all» (копирует всё в буфер). Данные из get_client_info.
- Горизонтальный ряд магазинов (Pinduoduo, Temu, Shein, JD.com, Taobao) — просто кнопки, открывают ссылку/приложение (на iOS 10 просто ссылку в Safari).
- Карусель промо-баннеров: `service/client/v1/fullscreen-banner`.
- «Useful tutorials» — список видео (ссылки открываются в Safari).

### 3. Order (посылки) — ГЛАВНАЯ ФУНКЦИЯ
- Переключатель вверху: Receive / Send.
- Список статусов (Receive) с иконками и счётчиками:
  Pending (`WAIT`), In stock (`WAREHOUSE`), On road (`WAY`), Sorting (`SORT_CENTER`), Send Branch (`SEND_BRANCH`), Branch (`IN_BRANCH`), At the courier (`ON_COURIER`), отдельной карточкой Received (`RECEVIED`, со счётчиком), и «Find lost item» (`lost_order_list`).
- Нажатие на статус → список посылок: `service/client/v1/order/page-by-status` с телом `{"status":"<КОД>","length":30,"start":0,"filter":{},"sortList":[{"name":"createTime","orderBy":"DESC"}]}`.
- В списке: «Select all», карточки посылок — № (`mailNo`, копируется), дата (`createTime`), заметка (add-note), бейдж Unpaid/Paid, цена `$ / ₸` (`price`). Низ экрана: Order count + To pay + кнопка «Pay».
- **Pay**: открывает ссылку оплаты в Safari (платёж внутри не реализуем). Оплату бери из `price`/`account_payment` только для показа суммы.
- Заметки: `order/add-note`, `order/delete-note`.
- QR посылки: `order/qr` + `order/can_show_qrcode`.

### 4. Карточка посылки
Все поля: трек-код (копировать), статус, вес, страна, пункт выдачи, дата, цена, история статусов. Данные из элемента списка page-by-status.

### 5. Branch / Pickup (карта отделений)
Эндпоинты: `service/client/common/branch_listV2` (список отделений с координатами), `service/public/branch/regions`, `service/client/common/jana_city_list`.
- Карта **MapKit** с зелёными пинами отделений.
- Нижняя карточка выбранного: адрес, код (`JPxx`), часы работы, телефон (кнопка позвонить), расстояние, кнопка «Route» (открыть Apple Maps с маршрутом), кнопка «Select».

### 6. Message (сообщения/новости)
Эндпоинт: `service/public/app_article_list` + категории. Список: 24/7 support, News, Order status, Rate, Wallet, Promotions.

### 7. Profile (профиль)
Эндпоинт: `service/client/auth/get_client_info`, `referral-bonus`.
- ID + скрытый номер телефона, переключатель языка, шестерёнка настроек.
- Карточки Wallet (`$`) и Bonuses.
- «Personal data verified».
- Пункты: My address, Collection, Invite a friend, Enter promo code (`referral-bonus/enter-promo`), Tariffs (`tariff/region-prices`), Lessons, FAQ (`faq/category_list`), соцсети (ссылки).

### 8. Settings (настройки)
- Change account, Open branch, Prohibited items list, Contact information, Change password (`auth/update_password` / `reset_password`), About app, Night mode (тёмная тема), Select language (`common/language_update`), Logout (`v1/auth/logout` + удалить токен из Keychain), удаление аккаунта (`v2/auth/user-destroy`).

## Поведение функций (требования заказчика — всё должно реально работать)

- **Синхронизация с аккаунтом.** После входа всё тянется с сервера под мой аккаунт: адрес склада (Warehouse: Your ID, Phone, китайский адрес), баланс кошелька и бонусов, счётчики статусов, список посылок. Как в реальном приложении.
- **Отслеживание.** В Order видно, где едет товар: вкладки статусов с реальными посылками. Пример: моя посылка сейчас в статусе On road (`WAY`) — она должна там отображаться. Received показывает все полученные (у меня 139), с вкладками Received/Rejected.
- **Видео.** В «Useful tutorials» и уроках играют те же видео, что в реальном Jańa Post (ссылки/ролики приходят с сервера: `v1/home`, статьи). Воспроизводить через стандартный плеер (MPMoviePlayerController/AVPlayer) или открывать ссылку. На iOS 6–10 — не Metal, обычный плеер.
- **Языки.** Переключение языка меняет ВЕСЬ интерфейс. Контент с сервера приходит на выбранном языке через заголовок `lang` (kk/zh/ru/en/uz/ky/tg/mn) + `common/language_update`. Надписи самого приложения («Welcome», «Order», «Pay» и т.д.) перевести вручную через NSLocalizedString/strings-файлы для всех 8 языков: Қазақша, 中文, Русский, English, O'zbek, Кыргызча, Тоҷикӣ, Монгол хэл. По умолчанию — язык как в системе; у меня стоял English, поэтому интерфейс был английский. Поменял на русский — всё на русском, на монгольский — всё на монгольском.
- **Карта.** Карта отделений реально работает: нажал на пин (например «5-й микрорайон, 17/2» / JP124) — снизу выезжает карточка с адресом, кодом, часами (Daily 10:00–20:00, Open), телефоном (кнопка позвонить), рейтингом, расстоянием и кнопками Route (маршрут в Apple Maps) и Select. Данные из `branch_listV2`.
- **Соцсети разработчика (в Profile и Contact information).** Это соцсети разработчика приложения (меня), не Jańa Post. Иконки TikTok, YouTube, Telegram. По нажатию НЕ вводят никуда и не логинят. Поведение: на экране всплывает прямоугольная плашка (карточка/тост по центру) с заголовком «Разработчик» и ником соответствующей соцсети, и по ней открывается ссылка во внешнем приложении/Safari. Ники:
  - **TikTok:** `@iphone.4s67` → https://www.tiktok.com/@iphone.4s67
  - **YouTube:** `@iPhone4S.67` → https://www.youtube.com/@iPhone4S.67
  - **Telegram:** `@iphone4s_67` → https://t.me/iphone4s_67
  (Instagram можно убрать или добавить позже, если дам ник.)
- **Contact information.** Оставить реальные контакты Jańa Post: адрес «Қалқаман-2 шағын ауданы, Қарақұлова көш., 40 үй, 4 этаж», Email `info@janapost.kz`, Feedback `feedback@janapost.kz`, Call us `+7 777 027 53 40`, соцсети. Email и телефон — кликабельные (mailto/tel).

## Полный список эндпоинтов (из кода приложения)

Все на базе `https://api2.janapost.kz`, префикс пути `/` + строка ниже:

```
Вход/аккаунт:
 service/client/auth/get_sms              — запрос кода
 service/client/auth/loginbysms           — вход по коду → токен
 service/client/auth/login                — вход по паролю
 service/client/auth/refresh_token        — обновить токен
 service/client/auth/config               — настройки/проверка токена  (тело {"type":"mobile"})
 service/client/auth/get_client_info      — профиль, адрес склада, ID
 service/client/auth/update_password / reset_password
 service/client/v1/auth/logout            — выход
 service/client/v2/auth/user-destroy      — удалить аккаунт

Посылки:
 service/client/v1/order/page-by-status   — список по статусу (тело см. выше)
 service/client/v1/order                  — заказ/детали
 service/client/order/myorders_count      — счётчики
 service/client/v1/order/add-note / delete-note
 service/client/order/qr, v1/order/can_show_qrcode
 service/common/account_payment           — суммы к оплате
 service/client/common/lost_order_list/add/update/delete — потерянные

Отделения/карта:
 service/client/common/branch_listV2
 service/public/branch/regions
 service/public/branch_list_by_province
 service/client/common/jana_city_list
 service/client/v1/branch/delivery-availability-list

Главная/прочее:
 service/client/v1/home, service/client/v2/home
 service/client/v1/fullscreen-banner
 service/public/app_article_list          — новости/статьи
 service/client/faq/..., service/public/faq/category_list
 service/public/tariff/region-prices      — тарифы
 service/client/referral-bonus, referral-bonus/enter-promo
 service/public/get_last_version          — проверка версии
```

## Порядок сборки (строго по шагам, каждый проверяю на устройстве)

**Шаг 1 — связь и вход.** Экран ввода номера → get_sms → экран кода → loginbysms → сохранить токен. Затем один экран со списком посылок статуса `WAY`. На каждом запросе выводи сырой ответ сервера (status, message). Собрать IPA. Я проверю на 5C: приходит ли код, проходит ли вход, видна ли посылка. По ошибкам уточним имена полей тела.

**Шаг 2 — экран Order целиком.** 8 вкладок статусов + Received + карточка посылки + pull-to-refresh + пагинация + Keychain.

**Шаг 3 — дизайн.** Применить дизайн-систему выше ко всем экранам: цвета, карточки, кнопки, нижняя панель вкладок, бейджи. Подключить иконку приложения.

**Шаг 4 — карта отделений** (MapKit + branch_listV2) с нижней карточкой и маршрутом.

**Шаг 5 — Home, Profile, Settings, Message** по эндпоинтам выше.

**Шаг 6 — мелочи:** оплата через Safari, QR, заметки, смена языка, тёмная тема.

## Ограничения для старых устройств

- 32 бита (armv7/armv7s), iOS 6.0.
- Картинки грузить по мере показа, кешировать, не держать всё в памяти.
- JSON парсить через NSJSONSerialization.
- Проверить, что корневой сертификат ISRG Root X1 на устройстве установлен (без него HTTPS к серверу не откроется на старой iOS).
- Все экраны — нативный UIKit, без вебвью, кроме оплаты и внешних ссылок (магазины, видео, соцсети).

Всё, что пользователь/код посылает на сервер, идёт только на `api2.janapost.kz`. Номер, код, пароль, токен — не логировать.
