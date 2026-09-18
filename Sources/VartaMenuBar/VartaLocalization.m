#import "VartaLocalization.h"

BOOL VartaUseEnglish(void) {
    NSString *language = NSLocale.preferredLanguages.firstObject.lowercaseString;
    return [language hasPrefix:@"en"];
}

NSString *VartaString(NSString *key) {
    static NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *strings;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        strings = @{
            @"appTitle": @{ @"en": @"Varta Menu Bar", @"uk": @"Varta у рядку меню" },
            @"settingUp": @{ @"en": @"Setting up...", @"uk": @"Налаштування..." },
            @"checking": @{ @"en": @"Checking...", @"uk": @"Перевірка..." },
            @"refreshing": @{ @"en": @"Refreshing...", @"uk": @"Оновлення..." },
            @"alert": @{ @"en": @"Alert", @"uk": @"Тривога" },
            @"redAlert": @{ @"en": @"Red alert", @"uk": @"Червона тривога" },
            @"yellowAlert": @{ @"en": @"Yellow alert", @"uk": @"Жовта тривога" },
            @"partialAlert": @{ @"en": @"Partial alert", @"uk": @"Часткова тривога" },
            @"noAlert": @{ @"en": @"No alert", @"uk": @"Немає тривоги" },
            @"unavailable": @{ @"en": @"Unavailable", @"uk": @"Недоступно" },
            @"unknown": @{ @"en": @"Unknown", @"uk": @"Невідомо" },
            @"airRaidActive": @{ @"en": @"An alert is active", @"uk": @"Тривога активна" },
            @"redDetail": @{ @"en": @"Red-level alert is active", @"uk": @"Активна тривога червоного рівня" },
            @"yellowDetail": @{ @"en": @"Yellow-level alert is active", @"uk": @"Активна тривога жовтого рівня" },
            @"noAirRaid": @{ @"en": @"No active alert", @"uk": @"Активної тривоги немає" },
            @"partialDetail": @{ @"en": @"An alert is active in part of this region", @"uk": @"У частині цього регіону триває тривога" },
            @"couldNotCheck": @{ @"en": @"Could not retrieve the current status", @"uk": @"Не вдалося отримати поточний статус" },
            @"changeRegion": @{ @"en": @"Change Region...", @"uk": @"Змінити регіон..." },
            @"refreshNow": @{ @"en": @"Refresh Now", @"uk": @"Оновити зараз" },
            @"enableNotifications": @{ @"en": @"Enable Notifications", @"uk": @"Увімкнути сповіщення" },
            @"notificationSettings": @{ @"en": @"Notification Settings...", @"uk": @"Налаштування сповіщень..." },
            @"notificationsOn": @{ @"en": @"Notifications: On", @"uk": @"Сповіщення: увімкнено" },
            @"notificationsOff": @{ @"en": @"Notifications: Off", @"uk": @"Сповіщення: вимкнено" },
            @"soundOn": @{ @"en": @"Notification Sound: On", @"uk": @"Звук сповіщень: увімкнено" },
            @"soundOff": @{ @"en": @"Notification Sound: Off", @"uk": @"Звук сповіщень: вимкнено" },
            @"enableAutostart": @{ @"en": @"Launch at Login: Off", @"uk": @"Автозапуск: вимкнено" },
            @"autostartOn": @{ @"en": @"Launch at Login: On", @"uk": @"Автозапуск: увімкнено" },
            @"autostartApprovalRequired": @{ @"en": @"Launch at Login: Approval Required...", @"uk": @"Автозапуск: потрібен дозвіл..." },
            @"autostartFailed": @{ @"en": @"Could not change launch at login", @"uk": @"Не вдалося змінити налаштування автозапуску" },
            @"openSource": @{ @"en": @"Open Alert Source", @"uk": @"Відкрити джерело даних" },
            @"about": @{ @"en": @"About Varta Menu Bar", @"uk": @"Про Varta у рядку меню" },
            @"quit": @{ @"en": @"Quit Varta Menu Bar", @"uk": @"Завершити Varta у рядку меню" },
            @"selectRegion": @{ @"en": @"Select a region", @"uk": @"Оберіть регіон" },
            @"searchRegions": @{ @"en": @"Search regions", @"uk": @"Пошук регіонів" },
            @"choose": @{ @"en": @"Choose", @"uk": @"Обрати" },
            @"cancel": @{ @"en": @"Cancel", @"uk": @"Скасувати" },
            @"regionHelp": @{ @"en": @"Choose an oblast, district, or community. Kyiv city and Kyiv oblast are separate.", @"uk": @"Оберіть область, район або громаду. Київ і Київська область є окремими регіонами." },
            @"sourceHelp": @{ @"en": @"Data: siren.pp.ua public wrapper around UkraineAlarm. This is not an official emergency service.", @"uk": @"Дані: публічний сервіс siren.pp.ua на основі UkraineAlarm. Це не офіційна система оповіщення." },
            @"lastChecked": @{ @"en": @"Last successful check", @"uk": @"Остання успішна перевірка" },
            @"checkedAt": @{ @"en": @"Checked at", @"uk": @"Перевірено о" },
            @"checkFailedAt": @{ @"en": @"Check failed at", @"uk": @"Помилка перевірки о" },
            @"alertStarted": @{ @"en": @"Alert started", @"uk": @"Почалася тривога" },
            @"alertEnded": @{ @"en": @"Alert ended", @"uk": @"Тривога закінчилася" },
            @"airRaidReportedAt": @{ @"en": @"An air raid alert was reported at %@.", @"uk": @"Повітряну тривогу оголошено о %@." },
            @"alertEndedAt": @{ @"en": @"The alert ended at %@. Duration: %@.", @"uk": @"Тривога закінчилася о %@. Тривалість: %@." },
            @"alertReportedAt": @{ @"en": @"An alert was reported at %@.", @"uk": @"Тривогу оголошено о %@." },
            @"aboutMessage": @{ @"en": @"Varta Menu Bar monitors a selected Ukrainian region using a public API wrapper. It is informational software, not an official warning system.\n\nThe entire project was generated by AI and may contain mistakes.", @"uk": @"Varta у рядку меню стежить за обраним українським регіоном через публічний API-сервіс. Це інформаційне програмне забезпечення, а не офіційна система оповіщення.\n\nВесь проєкт згенеровано AI, тому він може містити помилки." },
            @"notificationsDenied": @{ @"en": @"Notifications are disabled in macOS. Open Notification Settings to enable them.", @"uk": @"Сповіщення вимкнено в macOS. Відкрийте налаштування сповіщень, щоб увімкнути їх." },
            @"openSettings": @{ @"en": @"Open Notification Settings", @"uk": @"Відкрити налаштування сповіщень" },
            @"notificationPrompt": @{ @"en": @"Would you like notifications when the selected region enters or leaves an alert? The first result establishes a baseline and will not notify.", @"uk": @"Бажаєте отримувати сповіщення про початок і завершення тривоги в обраному регіоні? Перший результат створить початковий стан без сповіщення." },
            @"notNow": @{ @"en": @"Not Now", @"uk": @"Не зараз" },
            @"types": @{ @"en": @"Alert types", @"uk": @"Типи загроз" },
            @"expandAll": @{ @"en": @"Expand All", @"uk": @"Розгорнути все" },
            @"collapseAll": @{ @"en": @"Collapse All", @"uk": @"Згорнути все" }
        };
    });

    NSDictionary<NSString *, NSString *> *localized = strings[key];
    NSString *languageKey = VartaUseEnglish() ? @"en" : @"uk";
    NSString *value = localized[languageKey];
    return value != nil ? value : key;
}
