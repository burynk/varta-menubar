#import "VartaTransliteration.h"

static unichar VartaCyrillicUpper(unichar c) {
    if (c >= 0x430 && c <= 0x44F) return (unichar)(c - 0x20); // а-я -> А-Я
    if (c == 0x456) return 0x406;                             // і -> І
    if (c == 0x457) return 0x407;                             // ї -> Ї
    if (c == 0x491) return 0x490;                             // ґ -> Ґ
    if (c == 0x454) return 0x404;                             // є -> Є
    return c;
}

static BOOL VartaIsCyrillic(unichar c) {
    unichar u = VartaCyrillicUpper(c);
    return (u >= L'А' && u <= L'Я') || u == 0x404 || u == 0x406 || u == 0x407 || u == 0x490;
}

static BOOL VartaIsCyrillicVowel(unichar c) {
    switch (VartaCyrillicUpper(c)) {
        case L'А': case L'Е': case 0x404: case L'И': case L'І': case 0x407: case L'О': case L'У': case L'Ю': case L'Я': return YES;
        default: return NO;
    }
}

static NSString *VartaLatinizeLetter(unichar c) {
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
        case L'Ж': return uppercase ? @"Zh" : @"zh";
        case L'З': return uppercase ? @"Z" : @"z";
        case L'И': return uppercase ? @"Y" : @"y";
        case L'І': return uppercase ? @"I" : @"i";
        case L'Ї': return uppercase ? @"Yi" : @"i";
        case L'Й': return uppercase ? @"I" : @"i";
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
        default: return nil;
    }
}

NSString *VartaLatinized(NSString *ukrainian) {
    if (ukrainian.length == 0) return ukrainian;
    NSMutableString *result = [NSMutableString stringWithCapacity:ukrainian.length * 2];
    NSUInteger length = ukrainian.length;
    unichar buffer[length];
    [ukrainian getCharacters:buffer range:NSMakeRange(0, length)];

    for (NSUInteger i = 0; i < length; i++) {
        unichar c = buffer[i];
        unichar upper = VartaCyrillicUpper(c);
        BOOL uppercase = (c == upper) && VartaIsCyrillic(c);

        // strip apostrophes and soft/hard signs
        if (c == L'\'' || c == L'’' || c == L'ʼ' || c == 0x2BC || upper == L'Ь' || upper == L'Ъ') continue;

        if (upper == L'Є' || upper == L'Ю' || upper == L'Я') {
            BOOL afterVowel = (i > 0 && VartaIsCyrillicVowel(buffer[i - 1])) || (i == 0);
            if (upper == L'Є') {
                [result appendString:afterVowel ? (uppercase ? @"Ie" : @"ie") : (uppercase ? @"Ye" : @"ye")];
            } else if (upper == L'Ю') {
                [result appendString:afterVowel ? (uppercase ? @"Iu" : @"iu") : (uppercase ? @"Yu" : @"yu")];
            } else {
                [result appendString:afterVowel ? (uppercase ? @"Ia" : @"ia") : (uppercase ? @"Ya" : @"ya")];
            }
            continue;
        }

        if (upper == L'Ж') {
            BOOL zhg = (i + 1 < length && VartaCyrillicUpper(buffer[i + 1]) == L'Г');
            [result appendString:zhg ? (uppercase ? @"Zgh" : @"zgh") : (uppercase ? @"Zh" : @"zh")];
            continue;
        }

        if (upper == L'Г') {
            BOOL zghRule = NO;
            if (i > 0 && VartaCyrillicUpper(buffer[i - 1]) == L'З' && i + 1 < length) {
                unichar next = VartaCyrillicUpper(buffer[i + 1]);
                zghRule = (next == L'Е' || next == L'І' || next == L'Ї' || next == L'Я' || next == L'Ю' || next == L'Ь');
            }
            [result appendString:zghRule ? (uppercase ? @"Gh" : @"gh") : (uppercase ? @"H" : @"h")];
            continue;
        }

        if (!VartaIsCyrillic(c)) {
            [result appendString:[NSString stringWithCharacters:&c length:1]];
            continue;
        }

        NSString *replacement = VartaLatinizeLetter(c);
        [result appendString:replacement != nil ? replacement : [NSString stringWithCharacters:&c length:1]];
    }
    return [result copy];
}
