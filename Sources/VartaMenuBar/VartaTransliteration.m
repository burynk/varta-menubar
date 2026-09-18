#import "VartaTransliteration.h"

static unichar VartaCyrillicUpper(unichar c) {
    if (c >= 0x430 && c <= 0x44F) return (unichar)(c - 0x20); // а-я -> А-Я
    if (c == 0x456) return 0x406;                             // і -> І
    if (c == 0x457) return 0x407;                             // ї -> Ї
    if (c == 0x491) return 0x490;                             // ґ -> Ґ
    if (c == 0x454) return 0x404;                             // є -> Є
    return c;
}

static NSString *VartaLatinizeLetter(unichar c, BOOL wordInitial) {
    unichar upper = VartaCyrillicUpper(c);
    BOOL uppercase = (c == upper);
    switch (upper) {
        case L'А': return uppercase ? @"A" : @"a";
        case L'Б': return uppercase ? @"B" : @"b";
        case L'В': return uppercase ? @"V" : @"v";
        case L'Г': return uppercase ? @"H" : @"h";
        case 0x490: return uppercase ? @"G" : @"g";
        case L'Д': return uppercase ? @"D" : @"d";
        case L'Е': return uppercase ? @"E" : @"e";
        case L'Є': return wordInitial ? (uppercase ? @"Ye" : @"ye") : (uppercase ? @"Ie" : @"ie");
        case L'Ж': return uppercase ? @"Zh" : @"zh";
        case L'З': return uppercase ? @"Z" : @"z";
        case L'И': return uppercase ? @"Y" : @"y";
        case L'І': return uppercase ? @"I" : @"i";
        case L'Ї': return wordInitial ? (uppercase ? @"Yi" : @"yi") : (uppercase ? @"I" : @"i");
        case L'Й': return wordInitial ? (uppercase ? @"Y" : @"y") : (uppercase ? @"I" : @"i");
        case L'К': return uppercase ? @"K" : @"k";
        case L'Л': return uppercase ? @"L" : @"l";
        case L'М': return uppercase ? @"M" : @"m";
        case L'Н': return uppercase ? @"N" : @"n";
        case L'О': return uppercase ? @"O" : @"o";
        case L'П': return uppercase ? @"P" : @"p";
        case L'Р': return uppercase ? @"R" : @"r";
        case L'С': return uppercase ? @"S" : @"s";
        case L'Т': return uppercase ? @"T" : @"t";
        case L'У': return uppercase ? @"U" : @"u";
        case L'Ф': return uppercase ? @"F" : @"f";
        case L'Х': return uppercase ? @"Kh" : @"kh";
        case L'Ц': return uppercase ? @"Ts" : @"ts";
        case L'Ч': return uppercase ? @"Ch" : @"ch";
        case L'Ш': return uppercase ? @"Sh" : @"sh";
        case L'Щ': return uppercase ? @"Shch" : @"shch";
        case L'Ю': return wordInitial ? (uppercase ? @"Yu" : @"yu") : (uppercase ? @"Iu" : @"iu");
        case L'Я': return wordInitial ? (uppercase ? @"Ya" : @"ya") : (uppercase ? @"Ia" : @"ia");
        default: return nil;
    }
}

NSString *VartaLatinized(NSString *ukrainian) {
    if (ukrainian.length == 0) return ukrainian;
    NSMutableString *result = [NSMutableString stringWithCapacity:ukrainian.length * 2];
    NSUInteger length = ukrainian.length;
    NSCharacterSet *wordCharacters = NSCharacterSet.alphanumericCharacterSet;
    NSCharacterSet *combiningMarks = NSCharacterSet.nonBaseCharacterSet;
    BOOL wordInitial = YES;

    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [ukrainian characterAtIndex:i];
        unichar upper = VartaCyrillicUpper(c);

        // Cabinet resolution No. 55: apostrophes and soft signs are omitted,
        // but do not make the following letter word-initial (Знам'янка -> Znamianka).
        if (c == L'\'' || c == L'’' || c == L'‘' || c == L'ʼ' || upper == L'Ь' || upper == L'Ъ') continue;

        NSString *replacement = VartaLatinizeLetter(c, wordInitial);
        // Every adjacent зг is zgh; жг remains zh followed by h.
        if (upper == L'Г' && i > 0 && VartaCyrillicUpper([ukrainian characterAtIndex:i - 1]) == L'З') {
            replacement = c == upper ? @"Gh" : @"gh";
        }
        [result appendString:replacement != nil ? replacement : [NSString stringWithCharacters:&c length:1]];
        // Spaces, hyphens, slashes, and other punctuation begin a new word.
        if (![combiningMarks characterIsMember:c]) wordInitial = ![wordCharacters characterIsMember:c];
    }
    return [result copy];
}
