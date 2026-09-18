#import <Foundation/Foundation.h>
#import "../Sources/VartaMenuBar/VartaTransliteration.h"

int main(void) {
    @autoreleasepool {
        // Official examples plus word boundaries, casing, and apostrophe variants.
        // https://ukraina.pasport.org.ua/faq/674
        NSArray<NSArray<NSString *> *> *cases = @[
            @[@"Ямпіль", @"Yampil"], @[@"Єнакієве", @"Yenakiieve"],
            @[@"Згурівська", @"Zghurivska"], @[@"Знам'янка", @"Znamianka"],
            @[@"Київ", @"Kyiv"], @[@"Їжакевич", @"Yizhakevych"],
            @[@"їжакевич", @"yizhakevych"], @[@"Йосипівка", @"Yosypivka"],
            @[@"йосипівка", @"yosypivka"], @[@"Кадиївка", @"Kadyivka"],
            @[@"Стрий", @"Stryi"], @[@"Олексій", @"Oleksii"],
            @[@"аї ай аЇ аЙ", @"ai ai aI aI"],
            @[@"Є Ї Й Ю Я", @"Ye Yi Y Yu Ya"],
            @[@"є ї й ю я", @"ye yi y yu ya"],
            @[@"АЄ АЇ АЙ АЮ АЯ", @"AIe AI AI AIu AIa"],
            @[@"Гаєвич", @"Haievych"], @[@"Короп'є", @"Koropie"],
            @[@"Мар'їне", @"Marine"], @[@"Юрій", @"Yurii"],
            @[@"Корюківка", @"Koriukivka"], @[@"Яготин", @"Yahotyn"],
            @[@"Костянтин", @"Kostiantyn"], @[@"Феодосія", @"Feodosiia"],
            @[@"Ужгород", @"Uzhhorod"], @[@"Згорани", @"Zghorany"],
            @[@"Розгон", @"Rozghon"], @[@"зг", @"zgh"],
            @[@"ЗГ", @"ZGh"], @[@"жг", @"zhh"],
            @[@"Знам’янка", @"Znamianka"], @[@"Знамʼянка", @"Znamianka"],
            @[@"Знам‘янка", @"Znamianka"], @[@"Верхня Яблунька", @"Verkhnia Yablunka"],
            @[@"Нові-Яриловичі", @"Novi-Yarylovychi"],
            @[@"Ямпіль/Єнакієве (Їжакевич)—Йосипівка", @"Yampil/Yenakiieve (Yizhakevych)—Yosypivka"],
            @[@"\tє\nї, й; ю: я.", @"\tye\nyi, y; yu: ya."],
            @[@"ASCII 123 😀 Київ", @"ASCII 123 😀 Kyiv"], @[@"", @""],
            @[@"Борщагівка", @"Borshchahivka"], @[@"Ґалаґан", @"Galagan"],
            @[@"Гадяч", @"Hadiach"], @[@"Донецьк", @"Donetsk"],
            @[@"Житомир", @"Zhytomyr"], @[@"Іващенко", @"Ivashchenko"],
            @[@"Запоріжжя", @"Zaporizhzhia"], @[@"Андрій", @"Andrii"],
            @[@"Харків", @"Kharkiv"], @[@"Біла Церква", @"Bila Tserkva"],
            @[@"Чернівці", @"Chernivtsi"], @[@"Щербухи", @"Shcherbukhy"],
            @[@"а\u0301я", @"a\u0301ia"]
        ];
        NSUInteger failures = 0;
        for (NSArray<NSString *> *pair in cases) {
            NSString *actual = VartaLatinized(pair[0]);
            if (![actual isEqualToString:pair[1]]) {
                NSLog(@"FAIL %@ => %@ (expected %@)", pair[0], actual, pair[1]);
                failures += 1;
            }
        }
        NSLog(@"%lu/%lu transliteration cases passed", (unsigned long)(cases.count - failures), (unsigned long)cases.count);
        return failures > 0;
    }
}
