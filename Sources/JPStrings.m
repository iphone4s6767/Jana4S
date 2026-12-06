#import "JPStrings.h"
#import "JPAPI.h"

NSString *const JPLanguageDidChangeNotification = @"JPLanguageDidChange";

static NSDictionary *JPTable(NSString *lang) {
	static NSDictionary *en, *ru;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		en = [NSDictionary dictionaryWithObjectsAndKeys:
			@"Welcome", @"welcome", @"Enter your phone number", @"enterPhone", @"Phone", @"phone",
			@"Do you agree with General Terms and Conditions?", @"terms", @"Get code", @"getCode",
			@"Enter the code", @"enterCode", @"Code sent to %@ via WhatsApp or SMS", @"codeSent",
			@"Resend code in %@", @"resendIn", @"Resend code", @"resend", @"Log in", @"login",
			@"Choose your preferred language", @"chooseLang", @"Choose your country", @"chooseCountry",
			@"Server response", @"serverResponse", @"Paste token", @"pasteToken",
			@"Paste a token (JWT) from the official app", @"pasteTokenHint", @"Please accept the terms", @"acceptTerms",
			@"Home", @"tab.home", @"Order", @"tab.order", @"Pickup", @"tab.pickup", @"Message", @"tab.message", @"Profile", @"tab.profile",
			@"Receive", @"receive", @"Send", @"send", @"Pending", @"st.WAIT", @"In stock", @"st.WAREHOUSE", @"On road", @"st.WAY",
			@"Sorting", @"st.SORT_CENTER", @"Send Branch", @"st.SEND_BRANCH", @"Branch", @"st.IN_BRANCH", @"At the courier", @"st.ON_COURIER",
			@"Received", @"st.RECEVIED", @"Rejected", @"rejected", @"Find lost item", @"lost", @"Select all", @"selectAll",
			@"Add note", @"addNote", @"Unpaid", @"unpaid", @"Paid", @"paid", @"Order count", @"orderCount", @"To pay", @"toPay", @"Pay", @"pay",
			@"No parcels", @"noParcels", @"Loading…", @"loading", @"Back", @"back", @"Parcel", @"parcel",
			@"Track number", @"f.mailNo", @"Status", @"f.status", @"Weight", @"f.weight", @"Country", @"f.srcCountry", @"Delivery", @"f.roadType",
			@"Pickup point", @"f.station", @"Created", @"f.createTime", @"Amount", @"f.price", @"Payment", @"f.payStatus",
			@"Copied", @"copied", @"Copy all", @"copyAll", @"Your ID", @"yourID", @"Address", @"address", @"Warehouse", @"warehouse",
			@"Delivery made simple", @"homeTitle", @"You order, we deliver!", @"homeSub", @"Branch", @"branch",
			@"Invite your friends and get 1000 ₸", @"invite", @"Useful tutorials", @"tutorials",
			@"Wallet", @"wallet", @"Bonuses", @"bonuses", @"Personal data", @"personal", @"Personal information verified", @"personalOK",
			@"My address", @"myAddress", @"Collection", @"collection", @"Invite a friend", @"inviteFriend", @"Enter promo code", @"promo",
			@"Tariffs", @"tariffs", @"Lessons", @"lessons", @"FAQ", @"faq", @"Developer", @"developer", @"Developer on social media", @"devSocial",
			@"Settings", @"settings", @"Change account", @"changeAccount", @"Open your branch", @"openBranch", @"Prohibited items list", @"prohibited",
			@"Contact information", @"contacts", @"Change password", @"changePassword", @"About app", @"about", @"Night mode", @"night",
			@"Select language", @"selectLanguage", @"Logout", @"logout", @"Log out of your account?", @"logoutConfirm",
			@"Call us", @"callUs", @"Email", @"email", @"Feedback", @"feedback", @"Jańa Post on social media", @"jpSocial",
			@"24/7 support", @"support", @"Always ready to help", @"supportSub", @"News", @"news", @"Order status", @"orderStatus",
			@"Rate", @"rate", @"Promotions", @"promotions",
			@"Payment opens in the official Jańa Post app.", @"payInfo",
			@"Coming in the next version.", @"soon", @"Cancel", @"cancel", @"OK", @"ok", @"Error", @"error",
			@"Jana 4S — unofficial parcel tracker for Jańa Post on old iPhones (iOS 6–10). Not affiliated with Jańa Post.", @"aboutText",
			@"Select", @"select", @"Route", @"route", @"Open", @"open", @"Contact", @"contact", @"Daily", @"daily", @"m away", @"mAway",
			@"Token expires", @"tokenExp", nil];
		ru = [NSDictionary dictionaryWithObjectsAndKeys:
			@"Добро пожаловать", @"welcome", @"Введите номер телефона", @"enterPhone", @"Телефон", @"phone",
			@"Вы согласны с Общими условиями?", @"terms", @"Получить код", @"getCode",
			@"Введите код", @"enterCode", @"Код отправлен на %@ через WhatsApp или SMS", @"codeSent",
			@"Повторно через %@", @"resendIn", @"Отправить код ещё раз", @"resend", @"Войти", @"login",
			@"Выберите язык", @"chooseLang", @"Выберите страну", @"chooseCountry",
			@"Ответ сервера", @"serverResponse", @"Вставить токен", @"pasteToken",
			@"Вставьте токен (JWT) из официального приложения", @"pasteTokenHint", @"Примите условия", @"acceptTerms",
			@"Главная", @"tab.home", @"Посылки", @"tab.order", @"Пункты", @"tab.pickup", @"Сообщения", @"tab.message", @"Профиль", @"tab.profile",
			@"Получение", @"receive", @"Отправка", @"send", @"В ожидании", @"st.WAIT", @"На складе", @"st.WAREHOUSE", @"В пути", @"st.WAY",
			@"Сортировка", @"st.SORT_CENTER", @"Доставляется", @"st.SEND_BRANCH", @"Отделение", @"st.IN_BRANCH", @"У курьера", @"st.ON_COURIER",
			@"Получено", @"st.RECEVIED", @"Отклонено", @"rejected", @"Найти потерянное", @"lost", @"Выбрать все", @"selectAll",
			@"Заметка", @"addNote", @"Не оплачено", @"unpaid", @"Оплачено", @"paid", @"Посылок", @"orderCount", @"К оплате", @"toPay", @"Оплатить", @"pay",
			@"Нет посылок", @"noParcels", @"Загрузка…", @"loading", @"Назад", @"back", @"Посылка", @"parcel",
			@"Трек-номер", @"f.mailNo", @"Статус", @"f.status", @"Вес", @"f.weight", @"Страна", @"f.srcCountry", @"Доставка", @"f.roadType",
			@"Пункт выдачи", @"f.station", @"Создана", @"f.createTime", @"Сумма", @"f.price", @"Оплата", @"f.payStatus",
			@"Скопировано", @"copied", @"Копировать всё", @"copyAll", @"Ваш ID", @"yourID", @"Адрес", @"address", @"Склад", @"warehouse",
			@"Доставка — это просто", @"homeTitle", @"Вы заказываете, мы доставляем!", @"homeSub", @"Отделение", @"branch",
			@"Пригласите друзей и получите 1000 ₸", @"invite", @"Полезные уроки", @"tutorials",
			@"Кошелёк", @"wallet", @"Бонусы", @"bonuses", @"Личные данные", @"personal", @"Личные данные подтверждены", @"personalOK",
			@"Мой адрес", @"myAddress", @"Избранное", @"collection", @"Пригласить друга", @"inviteFriend", @"Ввести промокод", @"promo",
			@"Тарифы", @"tariffs", @"Уроки", @"lessons", @"Вопросы и ответы", @"faq", @"Разработчик", @"developer", @"Разработчик в соцсетях", @"devSocial",
			@"Настройки", @"settings", @"Сменить аккаунт", @"changeAccount", @"Открыть своё отделение", @"openBranch", @"Запрещённые товары", @"prohibited",
			@"Контакты", @"contacts", @"Сменить пароль", @"changePassword", @"О приложении", @"about", @"Ночной режим", @"night",
			@"Язык", @"selectLanguage", @"Выйти", @"logout", @"Выйти из аккаунта?", @"logoutConfirm",
			@"Позвонить", @"callUs", @"Почта", @"email", @"Отзывы", @"feedback", @"Jańa Post в соцсетях", @"jpSocial",
			@"Поддержка 24/7", @"support", @"Всегда готовы помочь", @"supportSub", @"Новости", @"news", @"Статус заказа", @"orderStatus",
			@"Оценка", @"rate", @"Акции", @"promotions",
			@"Оплата открывается в официальном приложении Jańa Post.", @"payInfo",
			@"Будет в следующей версии.", @"soon", @"Отмена", @"cancel", @"OK", @"ok", @"Ошибка", @"error",
			@"Jana 4S — неофициальный трекер посылок Jańa Post для старых iPhone (iOS 6–10). Не связан с Jańa Post.", @"aboutText",
			@"Выбрать", @"select", @"Маршрут", @"route", @"Открыто", @"open", @"Контакт", @"contact", @"Ежедневно", @"daily", @"м от вас", @"mAway",
			@"Токен действует до", @"tokenExp", nil];
	});
	return [lang isEqualToString:@"ru"] ? ru : en;
}

NSString *JPT(NSString *key) {
	NSString *lang = [JPLanguage current];
	NSString *v = [JPTable(lang) objectForKey:key];
	if (!v && ([lang isEqualToString:@"kk"] || [lang isEqualToString:@"ky"] || [lang isEqualToString:@"tg"] || [lang isEqualToString:@"mn"])) {
		v = [JPTable(@"ru") objectForKey:key]; // Cyrillic-script languages read Russian more easily than English
	}
	return v ?: ([JPTable(@"en") objectForKey:key] ?: key);
}

@implementation JPLanguage

+ (NSArray *)codes {
	return [NSArray arrayWithObjects:@"kk", @"zh", @"ru", @"en", @"uz", @"ky", @"tg", @"mn", nil];
}

+ (NSString *)nameFor:(NSString *)code {
	NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:@"Қазақша", @"kk", @"中文", @"zh", @"Русский", @"ru", @"English", @"en",
		@"O'zbek", @"uz", @"Кыргызча", @"ky", @"Тоҷикӣ", @"tg", @"Монгол хэл", @"mn", nil];
	return [m objectForKey:code] ?: code;
}

+ (NSString *)flagFor:(NSString *)code {
	NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:@"🇰🇿", @"kk", @"🇨🇳", @"zh", @"🇷🇺", @"ru", @"🇺🇸", @"en",
		@"🇺🇿", @"uz", @"🇰🇬", @"ky", @"🇹🇯", @"tg", @"🇲🇳", @"mn", nil];
	return [m objectForKey:code] ?: @"🏳";
}

+ (NSString *)current {
	return [JPAPI shared].lang ?: @"ru";
}

+ (void)setCurrent:(NSString *)code {
	[JPAPI shared].lang = code;
	[[NSNotificationCenter defaultCenter] postNotificationName:JPLanguageDidChangeNotification object:nil];
}

@end
