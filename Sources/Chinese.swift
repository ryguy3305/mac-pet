import Foundation

/// A word to learn: 猫, māo, cat.
struct Word: Equatable {
    let hanzi: String, pinyin: String, meaning: String
}

/// What the pets teach, and what has been learned so far. Words come back after longer and longer waits for
/// as long as they are remembered, and start over when they are not.
enum Chinese {
    /// How long until a word is asked again, by how far along it is. It starts at 1 when it is first shown.
    static let waits: [TimeInterval] = [0, 2 * 60, 30 * 60, 86400, 3 * 86400, 7 * 86400, 21 * 86400, 60 * 86400]
    /// From here on a word counts as learned. It has been remembered on different days.
    static let learnedStep = 5
    /// From here on it is asked the harder way around, from English to Chinese.
    static let reversedStep = 3
    /// No new words while this many are still shaky.
    static let mostShaky = 8

    struct Progress: Equatable {
        var step: Int, due: Date
    }

    enum Lesson: Equatable {
        case new(Word)
        case question(Word, reversed: Bool)
    }

    /// By hanzi.
    static var progress: [String: Progress] {
        get {
            (UserDefaults.standard.dictionary(forKey: "chinese") ?? [:]).compactMapValues {
                guard let pair = $0 as? [Double], pair.count == 2, waits.indices.contains(Int(pair[0])) else { return nil }
                return Progress(step: Int(pair[0]), due: Date(timeIntervalSince1970: pair[1]))
            }
        }
        set { UserDefaults.standard.set(newValue.mapValues { [Double($0.step), $0.due.timeIntervalSince1970] }, forKey: "chinese") }
    }

    /// What is due, else a new word, else nothing. `eager` is when someone asked: then there is always something.
    static func next(in words: [Word], _ progress: [String: Progress], now: Date = Date(), eager: Bool = false) -> Lesson? {
        func due(_ w: Word) -> Date { progress[w.hanzi]!.due }
        let soonest = words.filter { progress[$0.hanzi] != nil }.min { due($0) < due($1) }
        func ask(_ w: Word) -> Lesson { .question(w, reversed: progress[w.hanzi]!.step >= reversedStep) }
        if let soonest, due(soonest) <= now { return ask(soonest) }
        if progress.values.filter({ $0.step < reversedStep }).count < mostShaky,
           let new = words.first(where: { progress[$0.hanzi] == nil }) { return .new(new) }
        return eager ? soonest.map(ask) : nil
    }

    static func shown(_ word: Word, in progress: inout [String: Progress], now: Date = Date()) {
        progress[word.hanzi] = Progress(step: 1, due: now + waits[1])
    }

    static func answered(_ word: Word, correctly: Bool, in progress: inout [String: Progress], now: Date = Date()) {
        guard correctly, let old = progress[word.hanzi] else { return shown(word, in: &progress, now: now) }
        guard old.due <= now else { return } // remembered, but too soon for that to say much
        let step = min(old.step + 1, waits.count - 1)
        progress[word.hanzi] = Progress(step: step, due: now + waits[step])
    }

    /// The right answer among three wrong ones, preferably words that have come up, which are harder to rule out.
    static func choices(for word: Word, in words: [Word], _ progress: [String: Progress]) -> [Word] {
        let others = words.filter { $0 != word }.shuffled()
        let met = others.filter { progress[$0.hanzi] != nil }, unmet = others.filter { progress[$0.hanzi] == nil }
        return ((met + unmet).prefix(3) + [word]).shuffled()
    }

    /// Reads it out. A process of its own, so that no speech engine stays in memory.
    static func speak(_ word: Word) {
        _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/say"), arguments: ["-v", "Tingting", "-r", "140", word.hanzi])
    }

    /// Everyday words, the most useful first. Read again for each lesson instead of being kept around.
    static var words: [Word] {
        list.split(separator: "\n").map {
            let parts = $0.split(separator: "|").map(String.init)
            return Word(hanzi: parts[0], pinyin: parts[1], meaning: parts[2])
        }
    }

    private static let list = """
    你好|nǐ hǎo|hello
    谢谢|xièxie|thank you
    再见|zàijiàn|goodbye
    猫|māo|cat
    狗|gǒu|dog
    我|wǒ|I, me
    你|nǐ|you
    他|tā|he, him
    她|tā|she, her
    是|shì|to be
    不|bù|not
    好|hǎo|good
    人|rén|person
    水|shuǐ|water
    茶|chá|tea
    吃|chī|to eat
    喝|hē|to drink
    一|yī|one
    二|èr|two
    三|sān|three
    四|sì|four
    五|wǔ|five
    六|liù|six
    七|qī|seven
    八|bā|eight
    九|jiǔ|nine
    十|shí|ten
    有|yǒu|to have
    没有|méiyǒu|to not have
    这|zhè|this
    那|nà|that
    什么|shénme|what
    谁|shéi|who
    哪儿|nǎr|where
    大|dà|big
    小|xiǎo|small
    多|duō|many
    少|shǎo|few
    很|hěn|very
    对不起|duìbuqǐ|sorry
    没关系|méi guānxi|it's okay, no problem
    不客气|bú kèqi|you're welcome
    请|qǐng|please
    爱|ài|to love
    喜欢|xǐhuan|to like
    想|xiǎng|to want to, to miss
    去|qù|to go
    来|lái|to come
    看|kàn|to look, to watch
    听|tīng|to listen
    说|shuō|to speak
    读|dú|to read aloud
    写|xiě|to write
    爸爸|bàba|dad
    妈妈|māma|mom
    儿子|érzi|son
    女儿|nǚ'ér|daughter
    朋友|péngyou|friend
    老师|lǎoshī|teacher
    学生|xuésheng|student
    同学|tóngxué|classmate
    学校|xuéxiào|school
    学习|xuéxí|to study
    家|jiā|home, family
    中国|Zhōngguó|China
    美国|Měiguó|the United States
    中文|Zhōngwén|Chinese language
    英文|Yīngwén|English language
    名字|míngzi|name
    叫|jiào|to be called
    今天|jīntiān|today
    明天|míngtiān|tomorrow
    昨天|zuótiān|yesterday
    现在|xiànzài|now
    年|nián|year
    月|yuè|month, moon
    星期|xīngqī|week
    上午|shàngwǔ|morning, before noon
    中午|zhōngwǔ|noon
    下午|xiàwǔ|afternoon
    点|diǎn|o'clock
    分钟|fēnzhōng|minute
    几|jǐ|how many, a few
    多少|duōshao|how much
    钱|qián|money
    块|kuài|yuan, piece
    买|mǎi|to buy
    卖|mài|to sell
    米饭|mǐfàn|cooked rice
    菜|cài|dish, vegetable
    水果|shuǐguǒ|fruit
    苹果|píngguǒ|apple
    杯子|bēizi|cup
    桌子|zhuōzi|table
    椅子|yǐzi|chair
    书|shū|book
    电脑|diànnǎo|computer
    电视|diànshì|television
    电影|diànyǐng|movie
    手机|shǒujī|cell phone
    打电话|dǎ diànhuà|to make a phone call
    衣服|yīfu|clothes
    东西|dōngxi|thing
    商店|shāngdiàn|shop
    饭店|fàndiàn|restaurant, hotel
    医院|yīyuàn|hospital
    医生|yīshēng|doctor
    火车站|huǒchēzhàn|train station
    飞机|fēijī|airplane
    出租车|chūzūchē|taxi
    开车|kāichē|to drive
    坐|zuò|to sit
    住|zhù|to live somewhere
    睡觉|shuìjiào|to sleep
    工作|gōngzuò|job, to work
    做|zuò|to do, to make
    会|huì|to know how to
    能|néng|to be able to
    可以|kěyǐ|may, to be allowed to
    认识|rènshi|to know a person
    知道|zhīdào|to know a fact
    高兴|gāoxìng|glad
    漂亮|piàoliang|pretty
    冷|lěng|cold
    热|rè|hot
    天气|tiānqì|weather
    下雨|xiàyǔ|to rain
    上|shàng|up, on
    下|xià|down, under
    里|lǐ|inside
    前面|qiánmiàn|in front
    后面|hòumiàn|behind
    怎么|zěnme|how
    怎么样|zěnmeyàng|how is it?
    为什么|wèishénme|why
    因为|yīnwèi|because
    所以|suǒyǐ|so, therefore
    但是|dànshì|but
    和|hé|and, with
    都|dōu|all, both
    太|tài|too, excessively
    也|yě|also
    还|hái|still
    最|zuì|most
    真|zhēn|really
    再|zài|again
    已经|yǐjīng|already
    一起|yìqǐ|together
    别|bié|don't
    要|yào|to want, to need
    给|gěi|to give
    找|zhǎo|to look for
    问|wèn|to ask
    回答|huídá|to answer
    告诉|gàosu|to tell
    懂|dǒng|to understand
    觉得|juéde|to feel, to think that
    希望|xīwàng|to hope
    帮助|bāngzhù|to help
    等|děng|to wait
    走|zǒu|to walk, to leave
    跑步|pǎobù|to run, to jog
    游泳|yóuyǒng|to swim
    唱歌|chànggē|to sing
    跳舞|tiàowǔ|to dance
    玩|wán|to play
    笑|xiào|to laugh, to smile
    开始|kāishǐ|to begin
    休息|xiūxi|to rest
    起床|qǐchuáng|to get out of bed
    洗|xǐ|to wash
    穿|chuān|to wear
    进|jìn|to enter
    出|chū|to go out
    到|dào|to arrive
    送|sòng|to give as a gift, to deliver
    介绍|jièshào|to introduce
    准备|zhǔnbèi|to prepare
    旅游|lǚyóu|to travel
    哥哥|gēge|older brother
    姐姐|jiějie|older sister
    弟弟|dìdi|younger brother
    妹妹|mèimei|younger sister
    丈夫|zhàngfu|husband
    妻子|qīzi|wife
    孩子|háizi|child
    男人|nánrén|man
    女人|nǚrén|woman
    早上|zǎoshang|early morning
    晚上|wǎnshang|evening
    时候|shíhou|time, moment
    小时|xiǎoshí|hour
    去年|qùnián|last year
    生日|shēngrì|birthday
    百|bǎi|hundred
    千|qiān|thousand
    第一|dì yī|first
    咖啡|kāfēi|coffee
    牛奶|niúnǎi|milk
    鸡蛋|jīdàn|egg
    面条|miàntiáo|noodles
    肉|ròu|meat
    鱼|yú|fish
    西瓜|xīguā|watermelon
    好吃|hǎochī|tasty
    红|hóng|red
    黑|hēi|black
    白|bái|white
    新|xīn|new
    旧|jiù|old, used
    高|gāo|tall
    长|cháng|long
    快|kuài|fast
    慢|màn|slow
    远|yuǎn|far
    近|jìn|near
    贵|guì|expensive
    便宜|piányi|cheap
    忙|máng|busy
    累|lèi|tired
    对|duì|correct
    错|cuò|wrong
    快乐|kuàilè|happy, joyful
    可能|kěnéng|maybe
    非常|fēicháng|extremely
    正在|zhèngzài|in the middle of doing
    就|jiù|right away, just
    比|bǐ|compared to
    从|cóng|from
    离|lí|distance away from
    左边|zuǒbian|left side
    右边|yòubian|right side
    旁边|pángbiān|beside
    外面|wàimiàn|outside
    身体|shēntǐ|body, health
    眼睛|yǎnjing|eye
    手|shǒu|hand
    头|tóu|head
    生病|shēngbìng|to get sick
    药|yào|medicine
    门|mén|door
    房间|fángjiān|room
    路|lù|road
    公司|gōngsī|company
    机场|jīchǎng|airport
    公共汽车|gōnggòng qìchē|bus
    自行车|zìxíngchē|bicycle
    地铁|dìtiě|subway
    票|piào|ticket
    报纸|bàozhǐ|newspaper
    手表|shǒubiǎo|wristwatch
    颜色|yánsè|color
    题|tí|exam question
    考试|kǎoshì|exam
    课|kè|class, lesson
    意思|yìsi|meaning
    问题|wèntí|question, problem
    事情|shìqing|matter, affair
    雪|xuě|snow
    太阳|tàiyáng|sun
    花|huā|flower
    树|shù|tree
    鸟|niǎo|bird
    兔子|tùzi|rabbit
    狐狸|húli|fox
    动物|dòngwù|animal
    可爱|kě'ài|cute
    """
}
