import Foundation

// MARK: - 지원 언어 (13개)

enum AppLang: String, CaseIterable, Identifiable {
    case ko, en, ja
    case zhHans = "zh-Hans", zhHant = "zh-Hant"
    case es, fr, de, it
    case pt = "pt-BR"
    case ru, hi, th
    var id: String { rawValue }

    /// 언어 이름은 그 언어로 표기 (어느 언어에서 봐도 자기 언어를 찾을 수 있게)
    var nativeName: String {
        switch self {
        case .ko: return "한국어"
        case .en: return "English"
        case .ja: return "日本語"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .es: return "Español"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .it: return "Italiano"
        case .pt: return "Português (Brasil)"
        case .ru: return "Русский"
        case .hi: return "हिन्दी"
        case .th: return "ไทย"
        }
    }

    var locale: Locale {
        switch self {
        case .ko: return Locale(identifier: "ko_KR")
        case .en: return Locale(identifier: "en_US")
        case .ja: return Locale(identifier: "ja_JP")
        case .zhHans: return Locale(identifier: "zh_Hans_CN")
        case .zhHant: return Locale(identifier: "zh_Hant_TW")
        case .es: return Locale(identifier: "es_ES")
        case .fr: return Locale(identifier: "fr_FR")
        case .de: return Locale(identifier: "de_DE")
        case .it: return Locale(identifier: "it_IT")
        case .pt: return Locale(identifier: "pt_BR")
        case .ru: return Locale(identifier: "ru_RU")
        case .hi: return Locale(identifier: "hi_IN")
        case .th: return Locale(identifier: "th_TH")
        }
    }

    /// 요일을 날짜 뒤에 붙이는 언어 (2026/12/14 (월))
    var weekdayAfter: Bool { [.ko, .ja, .zhHans, .zhHant].contains(self) }

    var isLatin: Bool { [.en, .es, .fr, .de, .it, .pt].contains(self) }

    /// 시스템 선호 언어 중 지원하는 첫 언어. 없으면 영어.
    static let system: AppLang = {
        for id in Locale.preferredLanguages {
            let l = id.lowercased()
            if l.hasPrefix("zh") {
                return (l.contains("hant") || l.contains("-tw") || l.contains("-hk") || l.contains("-mo")) ? .zhHant : .zhHans
            }
            if l.hasPrefix("pt") { return .pt }
            if let m = AppLang.allCases.first(where: { l.hasPrefix($0.rawValue.lowercased()) }) { return m }
        }
        return .en
    }()

    /// 번역표에서의 위치 (ko 는 키 자체)
    fileprivate var column: Int? {
        switch self {
        case .ko: return nil
        case .en: return 0
        case .ja: return 1
        case .zhHans: return 2
        case .zhHant: return 3
        case .es: return 4
        case .fr: return 5
        case .de: return 6
        case .it: return 7
        case .pt: return 8
        case .ru: return 9
        case .hi: return 10
        case .th: return 11
        }
    }
}

/// UI 문자열 번역. 키는 한국어 원문.
func L(_ key: String) -> String {
    guard let col = Prefs.shared.uiLang.column else { return key }
    guard let row = L10n.table[key], col < row.count else { return key }
    return row[col]
}

enum L10n {
    // 열 순서: en, ja, zh-Hans, zh-Hant, es, fr, de, it, pt-BR, ru, hi, th
    static let table: [String: [String]] = [
        // 탭
        "일반": ["General", "一般", "通用", "一般", "General", "Général", "Allgemein", "Generali", "Geral", "Основные", "सामान्य", "ทั่วไป"],
        "외관": ["Appearance", "外観", "外观", "外觀", "Apariencia", "Apparence", "Darstellung", "Aspetto", "Aparência", "Оформление", "रूप-रंग", "ลักษณะ"],
        "단축키": ["Shortcuts", "ショートカット", "快捷键", "快速鍵", "Atajos", "Raccourcis", "Kurzbefehle", "Scorciatoie", "Atalhos", "Клавиши", "शॉर्टकट", "ปุ่มลัด"],
        "정보": ["About", "情報", "关于", "關於", "Acerca de", "À propos", "Info", "Info", "Sobre", "О программе", "परिचय", "เกี่ยวกับ"],

        // 일반
        "로그인 시 열기": ["Open at Login", "ログイン時に開く", "登录时打开", "登入時開啟", "Abrir al iniciar sesión", "Ouvrir à la connexion", "Beim Anmelden öffnen", "Apri al login", "Abrir ao iniciar sessão", "Открывать при входе", "लॉगिन पर खोलें", "เปิดเมื่อเข้าสู่ระบบ"],
        "메뉴 막대에 표시": ["Show in Menu Bar", "メニューバーに表示", "在菜单栏中显示", "在選單列中顯示", "Mostrar en la barra de menús", "Afficher dans la barre des menus", "In der Menüleiste anzeigen", "Mostra nella barra dei menu", "Mostrar na barra de menus", "Показывать в строке меню", "मेनू बार में दिखाएँ", "แสดงในแถบเมนู"],
        "메뉴 막대 아이콘을 끄면 ⌥⌘T로 시계를 켜고, 앱을 다시 열어 설정에 들어갈 수 있습니다.": [
            "Without the menu bar icon, press ⌥⌘T to show the clock and reopen the app to get to Settings.",
            "メニューバーのアイコンを非表示にした場合は、⌥⌘Tで時計を表示し、アプリをもう一度開くと設定に入れます。",
            "关闭菜单栏图标后，可用 ⌥⌘T 显示时钟，再次打开应用即可进入设置。",
            "關閉選單列圖像後，可用 ⌥⌘T 顯示時鐘，再次開啟 App 即可進入設定。",
            "Sin el icono de la barra de menús, pulsa ⌥⌘T para mostrar el reloj y vuelve a abrir la app para ir a Ajustes.",
            "Sans l’icône de la barre des menus, utilisez ⌥⌘T pour afficher l’horloge et rouvrez l’app pour accéder aux réglages.",
            "Ohne Menüleistensymbol zeigst du die Uhr mit ⌥⌘T an. Die Einstellungen erreichst du, indem du die App erneut öffnest.",
            "Senza l’icona nella barra dei menu, usa ⌥⌘T per mostrare l’orologio e riapri l’app per accedere alle impostazioni.",
            "Sem o ícone na barra de menus, use ⌥⌘T para mostrar o relógio e abra o app novamente para acessar os ajustes.",
            "Без значка в строке меню показывайте часы клавишами ⌥⌘T, а настройки открывайте повторным запуском приложения.",
            "मेनू बार आइकन बंद होने पर घड़ी दिखाने के लिए ⌥⌘T दबाएँ, और सेटिंग्स के लिए ऐप फिर से खोलें।",
            "เมื่อปิดไอคอนในแถบเมนู ให้กด ⌥⌘T เพื่อแสดงนาฬิกา และเปิดแอปอีกครั้งเพื่อเข้าการตั้งค่า"],
        "언어 및 지역": ["Language & Region", "言語と地域", "语言与地区", "語言與地區", "Idioma y región", "Langue et région", "Sprache & Region", "Lingua e regione", "Idioma e região", "Язык и регион", "भाषा और क्षेत्र", "ภาษาและภูมิภาค"],
        "앱 언어": ["App Language", "アプリの言語", "应用语言", "App 語言", "Idioma de la app", "Langue de l’app", "App-Sprache", "Lingua dell’app", "Idioma do app", "Язык приложения", "ऐप की भाषा", "ภาษาของแอป"],
        "시스템 설정 따름": ["System Default", "システム設定に従う", "跟随系统", "跟隨系統", "Según el sistema", "Réglage du système", "Systemstandard", "Come il sistema", "Padrão do sistema", "Как в системе", "सिस्टम डिफ़ॉल्ट", "ตามระบบ"],
        "시간대": ["Time Zone", "タイムゾーン", "时区", "時區", "Zona horaria", "Fuseau horaire", "Zeitzone", "Fuso orario", "Fuso horário", "Часовой пояс", "समय क्षेत्र", "เขตเวลา"],
        "다른 시간대를 고르면 시계 아래에 도시 코드가 함께 표시됩니다.": [
            "When you choose another time zone, its city code appears under the clock.",
            "別のタイムゾーンを選ぶと、時計の下に都市コードが表示されます。",
            "选择其他时区时，时钟下方会显示城市代码。",
            "選擇其他時區時，時鐘下方會顯示城市代碼。",
            "Si eliges otra zona horaria, su código de ciudad aparece bajo el reloj.",
            "Si vous choisissez un autre fuseau, le code de la ville s’affiche sous l’horloge.",
            "Bei einer anderen Zeitzone erscheint der Städtecode unter der Uhr.",
            "Se scegli un altro fuso orario, il codice della città compare sotto l’orologio.",
            "Ao escolher outro fuso horário, o código da cidade aparece abaixo do relógio.",
            "Если выбран другой часовой пояс, под часами показывается код города.",
            "दूसरा समय क्षेत्र चुनने पर घड़ी के नीचे शहर का कोड दिखता है।",
            "เมื่อเลือกเขตเวลาอื่น รหัสเมืองจะแสดงใต้นาฬิกา"],
        "시간": ["Time", "時刻", "时间", "時間", "Hora", "Heure", "Uhrzeit", "Ora", "Hora", "Время", "समय", "เวลา"],
        "24시간제": ["24-Hour Time", "24時間表示", "24小时制", "24小時制", "Formato de 24 horas", "Format 24 heures", "24-Stunden-Format", "Formato 24 ore", "Formato de 24 horas", "24-часовой формат", "24-घंटे का समय", "เวลาแบบ 24 ชั่วโมง"],
        "오전/오후 표기": ["AM/PM Label", "午前/午後の表記", "上午/下午标签", "上午/下午標示", "Indicador AM/PM", "Indicateur AM/PM", "AM/PM-Anzeige", "Indicatore AM/PM", "Indicador AM/PM", "Обозначение AM/PM", "AM/PM लेबल", "ป้าย AM/PM"],
        "초 표시": ["Show Seconds", "秒を表示", "显示秒", "顯示秒", "Mostrar segundos", "Afficher les secondes", "Sekunden anzeigen", "Mostra secondi", "Mostrar segundos", "Показывать секунды", "सेकंड दिखाएँ", "แสดงวินาที"],
        "밀리초 표시": ["Show Milliseconds", "ミリ秒を表示", "显示毫秒", "顯示毫秒", "Mostrar milisegundos", "Afficher les millisecondes", "Millisekunden anzeigen", "Mostra millisecondi", "Mostrar milissegundos", "Показывать миллисекунды", "मिलीसेकंड दिखाएँ", "แสดงมิลลิวินาที"],
        "콜론 깜빡임": ["Blink Colon", "コロンを点滅", "冒号闪烁", "冒號閃爍", "Parpadeo de los dos puntos", "Faire clignoter les deux-points", "Doppelpunkt blinkt", "Lampeggio dei due punti", "Piscar dois-pontos", "Мигающее двоеточие", "कोलन टिमटिमाए", "โคลอนกะพริบ"],
        "하루 진행률": ["Day Progress", "1日の進捗", "今日进度", "今日進度", "Progreso del día", "Progression du jour", "Tagesfortschritt", "Avanzamento del giorno", "Progresso do dia", "Прогресс дня", "दिन की प्रगति", "ความคืบหน้าของวัน"],
        "날짜": ["Date", "日付", "日期", "日期", "Fecha", "Date", "Datum", "Data", "Data", "Дата", "तारीख", "วันที่"],
        "날짜 표시": ["Show Date", "日付を表示", "显示日期", "顯示日期", "Mostrar fecha", "Afficher la date", "Datum anzeigen", "Mostra data", "Mostrar data", "Показывать дату", "तारीख दिखाएँ", "แสดงวันที่"],
        "형식": ["Format", "形式", "格式", "格式", "Formato", "Format", "Format", "Formato", "Formato", "Формат", "प्रारूप", "รูปแบบ"],
        "언어": ["Language", "言語", "语言", "語言", "Idioma", "Langue", "Sprache", "Lingua", "Idioma", "Язык", "भाषा", "ภาษา"],
        "앱 언어와 같게": ["Same as App", "アプリと同じ", "与应用相同", "與 App 相同", "Igual que la app", "Comme l’app", "Wie die App", "Come l’app", "Igual ao app", "Как в приложении", "ऐप के समान", "เหมือนแอป"],
        "요일 표시": ["Show Weekday", "曜日を表示", "显示星期", "顯示星期", "Mostrar día de la semana", "Afficher le jour", "Wochentag anzeigen", "Mostra giorno della settimana", "Mostrar dia da semana", "Показывать день недели", "सप्ताह का दिन दिखाएँ", "แสดงวันในสัปดาห์"],
        "미리보기": ["Preview", "プレビュー", "预览", "預覽", "Vista previa", "Aperçu", "Vorschau", "Anteprima", "Pré-visualização", "Просмотр", "पूर्वावलोकन", "ตัวอย่าง"],
        "디지털 숫자 스타일에서는 영문과 숫자를 세그먼트로, 그 밖의 글자는 일반 서체로 같은 높이에 맞춰 표시합니다.": [
            "In the Digital style, Latin letters and digits use segments; other scripts use a regular font matched to the same height.",
            "デジタルスタイルでは英字と数字をセグメントで、その他の文字は同じ高さに揃えた通常フォントで表示します。",
            "数码风格下，拉丁字母和数字以段码显示，其他文字以等高的普通字体显示。",
            "數位風格下，拉丁字母和數字以段碼顯示，其他文字以等高的一般字體顯示。",
            "En el estilo Digital, las letras latinas y los números usan segmentos; los demás alfabetos usan una fuente normal a la misma altura.",
            "En style Numérique, les lettres latines et les chiffres utilisent des segments ; les autres écritures, une police standard de même hauteur.",
            "Im Digitalstil erscheinen lateinische Buchstaben und Ziffern als Segmente, andere Schriften in einer normalen Schrift gleicher Höhe.",
            "Nello stile Digitale lettere latine e numeri usano i segmenti; gli altri alfabeti un font normale alla stessa altezza.",
            "No estilo Digital, letras latinas e números usam segmentos; outras escritas usam uma fonte comum na mesma altura.",
            "В цифровом стиле латинские буквы и цифры рисуются сегментами, остальные письменности — обычным шрифтом той же высоты.",
            "डिजिटल शैली में लैटिन अक्षर और अंक सेगमेंट से, और अन्य लिपियाँ उसी ऊँचाई के सामान्य फ़ॉन्ट में दिखती हैं।",
            "ในสไตล์ดิจิทัล ตัวอักษรละตินและตัวเลขแสดงเป็นเซกเมนต์ ส่วนอักษรอื่นใช้ฟอนต์ปกติที่ความสูงเท่ากัน"],
        "표시": ["Display", "表示", "显示", "顯示", "Visualización", "Affichage", "Anzeige", "Visualizzazione", "Exibição", "Отображение", "प्रदर्शन", "การแสดงผล"],
        "모든 데스크탑에 표시": ["Show on All Desktops", "すべてのデスクトップに表示", "在所有桌面上显示", "在所有桌面上顯示", "Mostrar en todos los escritorios", "Afficher sur tous les bureaux", "Auf allen Schreibtischen anzeigen", "Mostra su tutte le scrivanie", "Mostrar em todas as mesas", "На всех рабочих столах", "सभी डेस्कटॉप पर दिखाएँ", "แสดงบนเดสก์ท็อปทั้งหมด"],
        "화면 공유 및 녹화에서 가리기": ["Hide in Screen Sharing & Recording", "画面共有と収録で隠す", "在屏幕共享和录制中隐藏", "在螢幕共享與錄製中隱藏", "Ocultar al compartir y grabar", "Masquer en partage et enregistrement", "Bei Freigabe und Aufnahme ausblenden", "Nascondi in condivisione e registrazione", "Ocultar ao compartilhar e gravar", "Скрывать при показе и записи экрана", "शेयर और रिकॉर्डिंग में छिपाएँ", "ซ่อนเมื่อแชร์และบันทึกหน้าจอ"],
        "화면 공유·녹화·스크린샷에 시계가 나오지 않습니다.": [
            "The clock won’t appear in screen sharing, recordings or screenshots.",
            "画面共有、収録、スクリーンショットに時計が映りません。",
            "时钟不会出现在屏幕共享、录制和截图中。",
            "時鐘不會出現在螢幕共享、錄製和截圖中。",
            "El reloj no aparecerá al compartir pantalla, en grabaciones ni en capturas.",
            "L’horloge n’apparaîtra pas dans les partages d’écran, enregistrements ou captures.",
            "Die Uhr erscheint nicht in Bildschirmfreigaben, Aufnahmen oder Bildschirmfotos.",
            "L’orologio non comparirà in condivisioni, registrazioni o istantanee dello schermo.",
            "O relógio não aparecerá em compartilhamentos, gravações ou capturas de tela.",
            "Часы не видны при демонстрации экрана, в записях и на снимках экрана.",
            "घड़ी स्क्रीन शेयर, रिकॉर्डिंग या स्क्रीनशॉट में नहीं दिखेगी।",
            "นาฬิกาจะไม่ปรากฏในการแชร์หน้าจอ การบันทึก หรือภาพหน้าจอ"],

        // 외관
        "테마": ["Theme", "テーマ", "主题", "主題", "Tema", "Thème", "Thema", "Tema", "Tema", "Тема", "थीम", "ธีม"],
        "숫자 스타일": ["Number Style", "数字のスタイル", "数字样式", "數字樣式", "Estilo de números", "Style des chiffres", "Ziffernstil", "Stile numeri", "Estilo dos números", "Стиль цифр", "अंक शैली", "รูปแบบตัวเลข"],
        "디지털": ["Digital", "デジタル", "数码", "數位", "Digital", "Numérique", "Digital", "Digitale", "Digital", "Цифровой", "डिजिटल", "ดิจิทัล"],
        "크기 및 위치": ["Size & Position", "サイズと位置", "大小与位置", "大小與位置", "Tamaño y posición", "Taille et position", "Größe & Position", "Dimensioni e posizione", "Tamanho e posição", "Размер и положение", "आकार और स्थिति", "ขนาดและตำแหน่ง"],
        "크기": ["Size", "サイズ", "大小", "大小", "Tamaño", "Taille", "Größe", "Dimensioni", "Tamanho", "Размер", "आकार", "ขนาด"],
        "작게": ["Small", "小", "小", "小", "Pequeño", "Petit", "Klein", "Piccolo", "Pequeno", "Мельче", "छोटा", "เล็ก"],
        "크게": ["Large", "大", "大", "大", "Grande", "Grand", "Groß", "Grande", "Grande", "Крупнее", "बड़ा", "ใหญ่"],
        "불투명도": ["Opacity", "不透明度", "不透明度", "不透明度", "Opacidad", "Opacité", "Deckkraft", "Opacità", "Opacidade", "Непрозрачность", "अपारदर्शिता", "ความทึบ"],
        "투명": ["Clear", "透明", "透明", "透明", "Transp.", "Transp.", "Transp.", "Trasp.", "Transp.", "Прозр.", "पारदर्शी", "ใส"],
        "불투명": ["Solid", "不透明", "不透明", "不透明", "Opaco", "Opaque", "Deckend", "Opaco", "Opaco", "Плотно", "ठोस", "ทึบ"],
        "화면 가장자리에 붙이기": ["Snap to Screen Edges", "画面の端に吸着", "吸附到屏幕边缘", "貼齊螢幕邊緣", "Ajustar a los bordes", "Aimanter aux bords", "An Rändern einrasten", "Aggancia ai bordi", "Encaixar nas bordas", "Прилипать к краям", "किनारों पर चिपकाएँ", "ชิดขอบหน้าจอ"],
        "시계의 모서리나 가장자리를 드래그해도 크기를 바꿀 수 있습니다.": [
            "You can also resize the clock by dragging its corners or edges.",
            "時計の角や端をドラッグしてもサイズを変えられます。",
            "拖动时钟的角或边缘也可以调整大小。",
            "拖移時鐘的角落或邊緣也可以調整大小。",
            "También puedes cambiar el tamaño arrastrando las esquinas o los bordes del reloj.",
            "Vous pouvez aussi redimensionner l’horloge en faisant glisser ses coins ou ses bords.",
            "Du kannst die Größe auch ändern, indem du Ecken oder Ränder der Uhr ziehst.",
            "Puoi ridimensionare l’orologio anche trascinandone angoli o bordi.",
            "Você também pode redimensionar arrastando os cantos ou as bordas do relógio.",
            "Размер также можно менять, перетаскивая углы или края часов.",
            "घड़ी के कोने या किनारे खींचकर भी आकार बदला जा सकता है।",
            "ลากมุมหรือขอบของนาฬิกาเพื่อปรับขนาดได้เช่นกัน"],
        "디스플레이 효과": ["Display Effects", "表示効果", "显示效果", "顯示效果", "Efectos", "Effets d’affichage", "Anzeigeeffekte", "Effetti", "Efeitos", "Эффекты", "डिस्प्ले प्रभाव", "เอฟเฟกต์การแสดงผล"],
        "네온": ["Neon", "ネオン", "霓虹", "霓虹", "Neón", "Néon", "Neon", "Neon", "Neon", "Неон", "नियॉन", "นีออน"],
        "끔": ["Off", "オフ", "关", "關", "No", "Non", "Aus", "Off", "Não", "Выкл.", "बंद", "ปิด"],
        "강하게": ["Strong", "強", "强", "強", "Fuerte", "Fort", "Stark", "Forte", "Forte", "Сильно", "तेज़", "แรง"],
        "꺼진 세그먼트": ["Unlit Segments", "消灯セグメント", "未点亮段", "未點亮段", "Segmentos apagados", "Segments éteints", "Unbeleuchtete Segmente", "Segmenti spenti", "Segmentos apagados", "Пустые сегменты", "बुझे सेगमेंट", "เซกเมนต์ที่ดับ"],
        "숨김": ["Hidden", "非表示", "隐藏", "隱藏", "Ocultos", "Masqués", "Aus", "Nascosti", "Ocultos", "Скрыты", "छिपा", "ซ่อน"],
        "진하게": ["Strong", "濃い", "深", "深", "Fuerte", "Marqué", "Deutlich", "Marcati", "Fortes", "Ярко", "गहरा", "เข้ม"],
        "자간": ["Spacing", "字間", "字距", "字距", "Espaciado", "Espacement", "Abstand", "Spaziatura", "Espaçamento", "Интервал", "अंतराल", "ระยะห่าง"],
        "좁게": ["Tight", "狭く", "紧", "緊", "Estrecho", "Serré", "Eng", "Stretto", "Estreito", "Уже", "सघन", "แคบ"],
        "넓게": ["Wide", "広く", "宽", "寬", "Amplio", "Large", "Weit", "Largo", "Largo", "Шире", "चौड़ा", "กว้าง"],
        "기본값으로 되돌리기": ["Restore Defaults", "デフォルトに戻す", "恢复默认", "回復預設值", "Restaurar valores", "Valeurs par défaut", "Standard wiederherstellen", "Ripristina predefiniti", "Restaurar padrões", "Сбросить", "डिफ़ॉल्ट बहाल करें", "คืนค่าเริ่มต้น"],
        "네온은 숫자 주변으로 번지는 빛, 꺼진 세그먼트는 숫자 뒤에 희미하게 비치는 8 모양의 진하기입니다.": [
            "Neon is the glow around the digits. Unlit Segments sets how visible the faint 8s behind them are.",
            "ネオンは数字のまわりに広がる光、消灯セグメントは数字の後ろにうっすら見える8の濃さです。",
            "霓虹是数字周围扩散的光；未点亮段是数字后面隐约可见的 8 的深浅。",
            "霓虹是數字周圍擴散的光；未點亮段是數字後方隱約可見的 8 的深淺。",
            "Neón es el brillo alrededor de los dígitos. Segmentos apagados ajusta cuánto se ven los 8 tenues de detrás.",
            "Néon est la lueur autour des chiffres. Segments éteints règle la visibilité des 8 pâles derrière eux.",
            "Neon ist das Leuchten um die Ziffern. Unbeleuchtete Segmente bestimmt, wie deutlich die blassen 8er dahinter sind.",
            "Neon è il bagliore attorno alle cifre. Segmenti spenti regola quanto si vedono gli 8 tenui dietro.",
            "Neon é o brilho em volta dos dígitos. Segmentos apagados define quanto aparecem os 8 suaves atrás.",
            "Неон — свечение вокруг цифр. «Пустые сегменты» задают яркость бледных восьмёрок за ними.",
            "नियॉन अंकों के चारों ओर की चमक है। बुझे सेगमेंट पीछे दिखने वाले हल्के 8 की गहराई तय करते हैं।",
            "นีออนคือแสงเรืองรอบตัวเลข ส่วนเซกเมนต์ที่ดับคือความเข้มของเลข 8 จาง ๆ ด้านหลัง"],

        // 단축키
        "전역 단축키": ["Global Shortcuts", "グローバルショートカット", "全局快捷键", "全域快速鍵", "Atajos globales", "Raccourcis globaux", "Globale Kurzbefehle", "Scorciatoie globali", "Atalhos globais", "Глобальные клавиши", "ग्लोबल शॉर्टकट", "ปุ่มลัดส่วนกลาง"],
        "시계 표시 / 숨기기": ["Show / Hide Clock", "時計の表示/非表示", "显示/隐藏时钟", "顯示/隱藏時鐘", "Mostrar u ocultar reloj", "Afficher/masquer l’horloge", "Uhr ein-/ausblenden", "Mostra/nascondi orologio", "Mostrar/ocultar relógio", "Показать/скрыть часы", "घड़ी दिखाएँ / छिपाएँ", "แสดง/ซ่อนนาฬิกา"],
        "초 표시 켜기/끄기": ["Toggle Seconds", "秒の表示を切り替え", "切换秒显示", "切換秒顯示", "Activar/desactivar segundos", "Activer/désactiver les secondes", "Sekunden ein/aus", "Attiva/disattiva secondi", "Ativar/desativar segundos", "Вкл./выкл. секунды", "सेकंड चालू/बंद", "เปิด/ปิดวินาที"],
        "두 번 클릭하면 잠금 해제": ["Double-click to unlock", "ダブルクリックでロック解除", "双击解锁", "按兩下解鎖", "Doble clic para desbloquear", "Double-cliquer pour déverrouiller", "Zum Entsperren doppelklicken", "Doppio clic per sbloccare", "Clique duas vezes para destravar", "Дважды нажмите, чтобы открепить", "अनलॉक करने के लिए डबल-क्लिक करें", "ดับเบิลคลิกเพื่อปลดล็อก"],
        "위치 고정 (클릭 통과)": ["Lock Position (Click-Through)", "位置を固定(クリック透過)", "锁定位置（点击穿透）", "鎖定位置（點按穿透）", "Bloquear posición (clic a través)", "Verrouiller (clic traversant)", "Position sperren (durchklickbar)", "Blocca posizione (clic passante)", "Travar posição (clique atravessa)", "Закрепить (клики насквозь)", "स्थिति लॉक (क्लिक पार)", "ล็อกตำแหน่ง (คลิกทะลุ)"],
        "하루 진행률 켜기/끄기": ["Toggle Day Progress", "1日の進捗を切り替え", "切换今日进度", "切換今日進度", "Activar/desactivar progreso", "Activer/désactiver la progression", "Tagesfortschritt ein/aus", "Attiva/disattiva avanzamento", "Ativar/desativar progresso", "Вкл./выкл. прогресс дня", "दिन की प्रगति चालू/बंद", "เปิด/ปิดความคืบหน้าของวัน"],
        "전체화면 시계": ["Full-Screen Clock", "フルスクリーン時計", "全屏时钟", "全螢幕時鐘", "Reloj a pantalla completa", "Horloge plein écran", "Vollbilduhr", "Orologio a schermo intero", "Relógio em tela cheia", "Часы на весь экран", "फ़ुल-स्क्रीन घड़ी", "นาฬิกาเต็มจอ"],
        "전체화면 끝내기": ["Exit Full Screen", "フルスクリーンを終了", "退出全屏", "結束全螢幕", "Salir de pantalla completa", "Quitter le plein écran", "Vollbild beenden", "Esci da schermo intero", "Sair da tela cheia", "Выйти из полноэкранного режима", "फ़ुल स्क्रीन से बाहर", "ออกจากเต็มจอ"],
        "시계 위 마우스 조작": ["Mouse Actions on the Clock", "時計上のマウス操作", "时钟上的鼠标操作", "時鐘上的滑鼠操作", "Acciones del ratón en el reloj", "Actions de la souris", "Mausaktionen auf der Uhr", "Azioni del mouse sull’orologio", "Ações do mouse no relógio", "Действия мышью", "घड़ी पर माउस क्रियाएँ", "การใช้เมาส์บนนาฬิกา"],
        "클릭": ["Click", "クリック", "点按", "點按", "Clic", "Clic", "Klicken", "Clic", "Clique", "Щелчок", "क्लिक", "คลิก"],
        "창 버튼 표시": ["Show window buttons", "ウインドウボタンを表示", "显示窗口按钮", "顯示視窗按鈕", "Mostrar botones de ventana", "Afficher les boutons de fenêtre", "Fenstertasten anzeigen", "Mostra pulsanti finestra", "Mostrar botões da janela", "Показать кнопки окна", "विंडो बटन दिखाएँ", "แสดงปุ่มหน้าต่าง"],
        "더블클릭": ["Double-click", "ダブルクリック", "连按两次", "按兩下", "Doble clic", "Double-clic", "Doppelklicken", "Doppio clic", "Clique duplo", "Двойной щелчок", "डबल-क्लिक", "ดับเบิลคลิก"],
        "가장자리·모서리 드래그": ["Drag edges or corners", "端や角をドラッグ", "拖移边缘或角", "拖移邊緣或角落", "Arrastrar bordes o esquinas", "Glisser bords ou coins", "Ränder oder Ecken ziehen", "Trascina bordi o angoli", "Arrastar bordas ou cantos", "Тянуть края или углы", "किनारे या कोने खींचें", "ลากขอบหรือมุม"],
        "크기 조절": ["Resize", "サイズ変更", "调整大小", "調整大小", "Cambiar tamaño", "Redimensionner", "Größe ändern", "Ridimensiona", "Redimensionar", "Изменить размер", "आकार बदलें", "ปรับขนาด"],
        "스크롤": ["Scroll", "スクロール", "滚动", "捲動", "Desplazar", "Défilement", "Scrollen", "Scorrimento", "Rolar", "Прокрутка", "स्क्रॉल", "เลื่อน"],
        "드래그": ["Drag", "ドラッグ", "拖移", "拖移", "Arrastrar", "Glisser", "Ziehen", "Trascina", "Arrastar", "Перетаскивание", "खींचें", "ลาก"],
        "이동 (가장자리에 붙음)": ["Move (snaps to edges)", "移動(端に吸着)", "移动（吸附边缘）", "移動（貼齊邊緣）", "Mover (se ajusta a los bordes)", "Déplacer (aimanté aux bords)", "Bewegen (rastet ein)", "Sposta (si aggancia ai bordi)", "Mover (encaixa nas bordas)", "Переместить (прилипает к краям)", "खिसकाएँ (किनारों पर चिपके)", "ย้าย (ชิดขอบ)"],
        "화면 옆으로 던지면 숨기기": ["Flick to the side to hide", "画面の横に投げると隠す", "甩到屏幕侧边时隐藏", "甩到螢幕側邊時隱藏", "Ocultar al lanzarlo hacia un lado", "Masquer en la lançant sur le côté", "Beim Werfen zur Seite ausblenden", "Nascondi lanciandolo di lato", "Ocultar ao lançar para o lado", "Скрывать броском вбок", "किनारे की ओर उछालने पर छिपाएँ", "ซ่อนเมื่อปัดไปด้านข้าง"],
        "화면 옆으로 던지기": ["Flick to the side", "画面の横に投げる", "甩到屏幕侧边", "甩到螢幕側邊", "Lanzar hacia un lado", "Lancer sur le côté", "Zur Seite werfen", "Lancia di lato", "Lançar para o lado", "Бросок вбок", "किनारे की ओर उछालें", "ปัดไปด้านข้าง"],
        "시계 꺼내기": ["Bring the clock back", "時計を戻す", "取回时钟", "取回時鐘", "Recuperar el reloj", "Ramener l’horloge", "Uhr zurückholen", "Riporta l’orologio", "Trazer o relógio de volta", "Вернуть часы", "घड़ी वापस लाएँ", "นำนาฬิกากลับมา"],
        "일정 글자 크기": ["Event Text Size", "予定の文字サイズ", "日程文字大小", "行程文字大小", "Tamaño del texto de eventos", "Taille du texte des événements", "Textgröße der Termine", "Dimensione testo eventi", "Tamanho do texto dos eventos", "Размер текста событий", "कार्यक्रम के अक्षरों का आकार", "ขนาดตัวอักษรกิจกรรม"],
        "스냅 없이 이동": ["Move without snapping", "吸着せずに移動", "移动但不吸附", "移動但不貼齊", "Mover sin ajustar", "Déplacer sans aimanter", "Ohne Einrasten bewegen", "Sposta senza agganciare", "Mover sem encaixar", "Переместить без прилипания", "बिना चिपकाए खिसकाएँ", "ย้ายโดยไม่ชิดขอบ"],
        "초록 버튼": ["Green button", "緑のボタン", "绿色按钮", "綠色按鈕", "Botón verde", "Bouton vert", "Grüne Taste", "Pulsante verde", "Botão verde", "Зелёная кнопка", "हरा बटन", "ปุ่มสีเขียว"],
        "우클릭": ["Right-click", "右クリック", "右键点按", "按右鍵", "Clic derecho", "Clic droit", "Rechtsklick", "Clic destro", "Clique direito", "Правый щелчок", "राइट-क्लिक", "คลิกขวา"],
        "빠른 설정 메뉴": ["Quick settings menu", "クイック設定メニュー", "快速设置菜单", "快速設定選單", "Menú de ajustes rápidos", "Menu de réglages rapides", "Schnelleinstellungen", "Menu impostazioni rapide", "Menu de ajustes rápidos", "Меню быстрых настроек", "त्वरित सेटिंग मेनू", "เมนูตั้งค่าด่วน"],

        // 정보 · 온보딩
        "버전": ["Version", "バージョン", "版本", "版本", "Versión", "Version", "Version", "Versione", "Versão", "Версия", "संस्करण", "เวอร์ชัน"],
        "항상 위에 떠 있는 디지털 시계": ["A digital clock that floats above everything", "常に最前面に浮かぶデジタル時計", "始终悬浮在最前面的数码时钟", "永遠浮在最上層的數位時鐘", "Un reloj digital siempre por encima de todo", "Une horloge numérique toujours au premier plan", "Eine Digitaluhr, die über allem schwebt", "Un orologio digitale sempre in primo piano", "Um relógio digital sempre por cima de tudo", "Цифровые часы поверх всех окон", "हमेशा सबसे ऊपर तैरती डिजिटल घड़ी", "นาฬิกาดิจิทัลที่ลอยอยู่บนสุดเสมอ"],
        "아이콘": ["Icons", "アイコン", "图标", "圖像", "Iconos", "Icônes", "Symbole", "Icone", "Ícones", "Значки", "आइकन", "ไอคอน"],
        "서체": ["Font", "フォント", "字体", "字體", "Fuente", "Police", "Schrift", "Font", "Fonte", "Шрифт", "फ़ॉन्ट", "ฟอนต์"],
        "Tock이 준비됐어요": ["Tock is ready", "Tockの準備ができました", "Tock 已准备就绪", "Tock 已準備就緒", "Tock está listo", "Tock est prêt", "Tock ist bereit", "Tock è pronto", "O Tock está pronto", "Tock готов", "Tock तैयार है", "Tock พร้อมแล้ว"],
        "시계는 항상 모든 창 위에 떠 있어요.": ["The clock always floats above all windows.", "時計は常にすべてのウインドウの上に表示されます。", "时钟始终悬浮在所有窗口之上。", "時鐘永遠浮在所有視窗之上。", "El reloj siempre flota sobre todas las ventanas.", "L’horloge reste toujours au-dessus des fenêtres.", "Die Uhr schwebt immer über allen Fenstern.", "L’orologio resta sempre sopra tutte le finestre.", "O relógio fica sempre acima de todas as janelas.", "Часы всегда поверх всех окон.", "घड़ी हमेशा सभी विंडो के ऊपर रहती है।", "นาฬิกาจะลอยอยู่เหนือทุกหน้าต่างเสมอ"],
        "드래그해서 원하는 곳에 두세요": ["Drag it wherever you like", "ドラッグして好きな場所に置きましょう", "拖到任意位置", "拖移到任何位置", "Arrástralo donde quieras", "Faites-la glisser où vous voulez", "Zieh sie an eine beliebige Stelle", "Trascinalo dove vuoi", "Arraste para onde quiser", "Перетащите куда удобно", "जहाँ चाहें खींचकर रखें", "ลากไปวางตรงไหนก็ได้"],
        "화면 가장자리에 가까우면 자동으로 붙어요": ["It snaps to nearby screen edges", "画面の端に近づくと自動で吸着します", "靠近屏幕边缘会自动吸附", "靠近螢幕邊緣會自動貼齊", "Se ajusta solo a los bordes cercanos", "Elle s’aimante aux bords proches", "Sie rastet an nahen Rändern ein", "Si aggancia ai bordi vicini", "Encaixa sozinho nas bordas próximas", "Прилипает к краям экрана", "पास के किनारों पर अपने-आप चिपकती है", "ชิดขอบจอให้อัตโนมัติ"],
        "더블클릭하면 초가 켜지고 꺼져요": ["Double-click to toggle seconds", "ダブルクリックで秒を切り替え", "连按两次切换秒", "按兩下切換秒", "Doble clic para mostrar u ocultar segundos", "Double-cliquez pour les secondes", "Doppelklick schaltet Sekunden um", "Doppio clic per i secondi", "Clique duas vezes para os segundos", "Двойной щелчок — секунды", "डबल-क्लिक से सेकंड चालू/बंद", "ดับเบิลคลิกเพื่อเปิด/ปิดวินาที"],
        "메뉴 막대의 시계 아이콘에서 모든 설정": ["Everything is in the menu bar clock icon", "メニューバーの時計アイコンからすべて設定", "菜单栏时钟图标中包含所有设置", "選單列時鐘圖像中有所有設定", "Todo está en el icono de la barra de menús", "Tout se règle depuis l’icône de la barre des menus", "Alles im Uhrsymbol der Menüleiste", "Tutto dall’icona nella barra dei menu", "Tudo no ícone da barra de menus", "Всё — в значке в строке меню", "सब कुछ मेनू बार के घड़ी आइकन में", "ตั้งค่าทั้งหมดได้จากไอคอนนาฬิกาในแถบเมนู"],
        "우클릭 메뉴로도 바로 바꿀 수 있어요": ["Or right-click the clock for quick changes", "右クリックメニューでもすぐ変更できます", "也可以右键点按快速更改", "也可以按右鍵快速更改", "O haz clic derecho para cambios rápidos", "Ou clic droit pour des réglages rapides", "Oder per Rechtsklick schnell ändern", "Oppure clic destro per modifiche rapide", "Ou clique com o botão direito", "Или правый щелчок для быстрых настроек", "या तुरंत बदलाव के लिए राइट-क्लिक करें", "หรือคลิกขวาเพื่อเปลี่ยนอย่างรวดเร็ว"],
        "시작하기": ["Get Started", "はじめる", "开始使用", "開始使用", "Empezar", "Commencer", "Los geht’s", "Inizia", "Começar", "Начать", "शुरू करें", "เริ่มต้น"],

        "월 일 (글자)": ["Month Day (Text)", "月日(文字)", "月日（文字）", "月日（文字）", "Mes y día (texto)", "Mois et jour (texte)", "Monat und Tag (Text)", "Mese e giorno (testo)", "Mês e dia (texto)", "Месяц и день (текст)", "माह और दिन (पाठ)", "เดือนและวัน (ข้อความ)"],

        // 메뉴
        "시계 표시": ["Show Clock", "時計を表示", "显示时钟", "顯示時鐘", "Mostrar reloj", "Afficher l’horloge", "Uhr anzeigen", "Mostra orologio", "Mostrar relógio", "Показывать часы", "घड़ी दिखाएँ", "แสดงนาฬิกา"],
        "날짜 형식": ["Date Format", "日付の形式", "日期格式", "日期格式", "Formato de fecha", "Format de date", "Datumsformat", "Formato data", "Formato da data", "Формат даты", "तारीख प्रारूप", "รูปแบบวันที่"],
        "날짜 언어": ["Date Language", "日付の言語", "日期语言", "日期語言", "Idioma de la fecha", "Langue de la date", "Datumssprache", "Lingua della data", "Idioma da data", "Язык даты", "तारीख की भाषा", "ภาษาของวันที่"],
        "12시간제 (AM/PM)": ["12-Hour (AM/PM)", "12時間表示(AM/PM)", "12小时制（AM/PM）", "12小時制（AM/PM）", "12 horas (AM/PM)", "12 heures (AM/PM)", "12 Stunden (AM/PM)", "12 ore (AM/PM)", "12 horas (AM/PM)", "12 часов (AM/PM)", "12-घंटे (AM/PM)", "12 ชั่วโมง (AM/PM)"],
        "약하게": ["Weak", "弱", "弱", "弱", "Suave", "Faible", "Schwach", "Debole", "Fraco", "Слабо", "हल्का", "อ่อน"],
        "기본": ["Default", "標準", "默认", "預設", "Predeterminado", "Par défaut", "Standard", "Predefinito", "Padrão", "Обычно", "डिफ़ॉल्ट", "ค่าเริ่มต้น"],
        "최대": ["Max", "最大", "最大", "最大", "Máximo", "Max", "Maximum", "Massimo", "Máximo", "Максимум", "अधिकतम", "สูงสุด"],
        "아주 진하게": ["Very Strong", "とても濃い", "很深", "很深", "Muy fuerte", "Très marqué", "Sehr deutlich", "Molto marcati", "Muito fortes", "Очень ярко", "बहुत गहरा", "เข้มมาก"],
        "조금 좁게": ["Slightly Tight", "やや狭く", "稍紧", "稍緊", "Algo estrecho", "Un peu serré", "Etwas enger", "Un po’ stretto", "Um pouco estreito", "Чуть уже", "थोड़ा सघन", "แคบเล็กน้อย"],
        "조금 넓게": ["Slightly Wide", "やや広く", "稍宽", "稍寬", "Algo amplio", "Un peu large", "Etwas weiter", "Un po’ largo", "Um pouco largo", "Чуть шире", "थोड़ा चौड़ा", "กว้างเล็กน้อย"],
        "우상단으로 이동": ["Move to Top Right", "右上に移動", "移到右上角", "移到右上角", "Mover arriba a la derecha", "Placer en haut à droite", "Nach oben rechts", "Sposta in alto a destra", "Mover para o canto superior direito", "В правый верхний угол", "ऊपर दाईं ओर ले जाएँ", "ย้ายไปมุมขวาบน"],
        "설정…": ["Settings…", "設定…", "设置…", "設定…", "Ajustes…", "Réglages…", "Einstellungen …", "Impostazioni…", "Ajustes…", "Настройки…", "सेटिंग्स…", "การตั้งค่า…"],
        "설정": ["Settings", "設定", "设置", "設定", "Ajustes", "Réglages", "Einstellungen", "Impostazioni", "Ajustes", "Настройки", "सेटिंग्स", "การตั้งค่า"],
        "시계 숨기기": ["Hide Clock", "時計を隠す", "隐藏时钟", "隱藏時鐘", "Ocultar reloj", "Masquer l’horloge", "Uhr ausblenden", "Nascondi orologio", "Ocultar relógio", "Скрыть часы", "घड़ी छिपाएँ", "ซ่อนนาฬิกา"],
        "Tock 정보": ["About Tock", "Tockについて", "关于 Tock", "關於 Tock", "Acerca de Tock", "À propos de Tock", "Über Tock", "Informazioni su Tock", "Sobre o Tock", "О Tock", "Tock के बारे में", "เกี่ยวกับ Tock"],
        "Tock 종료": ["Quit Tock", "Tockを終了", "退出 Tock", "結束 Tock", "Salir de Tock", "Quitter Tock", "Tock beenden", "Esci da Tock", "Encerrar Tock", "Завершить Tock", "Tock बंद करें", "ออกจาก Tock"],
        "윈도우": ["Window", "ウインドウ", "窗口", "視窗", "Ventana", "Fenêtre", "Fenster", "Finestra", "Janela", "Окно", "विंडो", "หน้าต่าง"],
        "닫기": ["Close", "閉じる", "关闭", "關閉", "Cerrar", "Fermer", "Schließen", "Chiudi", "Fechar", "Закрыть", "बंद करें", "ปิด"],
        "메뉴 막대로 최소화": ["Minimize to Menu Bar", "メニューバーにしまう", "最小化到菜单栏", "縮到選單列", "Minimizar en la barra de menús", "Réduire dans la barre des menus", "In Menüleiste minimieren", "Riduci nella barra dei menu", "Minimizar na barra de menus", "Свернуть в строку меню", "मेनू बार में छोटा करें", "ย่อไปที่แถบเมนู"],
        "돌아가기": ["Back", "戻る", "返回", "返回", "Volver", "Retour", "Zurück", "Indietro", "Voltar", "Назад", "वापस", "กลับ"],

        // 타이머 · 스톱워치
        "%d분": ["%d min", "%d分", "%d 分钟", "%d 分鐘", "%d min", "%d min", "%d Min.", "%d min", "%d min", "%d мин", "%d मिनट", "%d นาที"],
        "%d시간": ["%d hr", "%d時間", "%d 小时", "%d 小時", "%d h", "%d h", "%d Std.", "%d h", "%d h", "%d ч", "%d घंटे", "%d ชม."],
        "%d일": ["%d d", "%d日", "%d 天", "%d 天", "%d d", "%d j", "%d T", "%d g", "%d d", "%d д", "%d दिन", "%d วัน"],
        "%d초": ["%d sec", "%d秒", "%d 秒", "%d 秒", "%d s", "%d s", "%d Sek.", "%d s", "%d s", "%d с", "%d सेकंड", "%d วินาที"],
        "%d분 남았습니다.": ["%d min left.", "残り%d分です。", "还剩 %d 分钟。", "還剩 %d 分鐘。", "Quedan %d min.", "Plus que %d min.", "Noch %d Min.", "Mancano %d min.", "Faltam %d min.", "Осталось %d мин.", "%d मिनट बाकी।", "เหลืออีก %d นาที"],
        "%d초 남았습니다.": ["%d sec left.", "残り%d秒です。", "还剩 %d 秒。", "還剩 %d 秒。", "Quedan %d s.", "Plus que %d s.", "Noch %d Sek.", "Mancano %d s.", "Faltam %d s.", "Осталось %d с.", "%d सेकंड बाकी।", "เหลืออีก %d วินาที"],
        "%d분 남음": ["%d min left", "残り%d分", "剩 %d 分钟", "剩 %d 分鐘", "Quedan %d min", "Reste %d min", "Noch %d min", "Mancano %d min", "Faltam %d min", "Ост. %d мин", "%d मिनट बाकी", "เหลือ %d นาที"],
        "%d초 남음": ["%d sec left", "残り%d秒", "剩 %d 秒", "剩 %d 秒", "Quedan %d s", "Reste %d s", "Noch %d s", "Mancano %d s", "Faltam %d s", "Ост. %d с", "%d सेकंड बाकी", "เหลือ %d วินาที"],
        "%d분 전": ["%d min before", "%d分前", "提前 %d 分钟", "提前 %d 分鐘", "%d min antes", "%d min avant", "%d Min. vorher", "%d min prima", "%d min antes", "За %d мин", "%d मिनट पहले", "ก่อน %d นาที"],
        "%d초 전": ["%d sec before", "%d秒前", "提前 %d 秒", "提前 %d 秒", "%d s antes", "%d s avant", "%d Sek. vorher", "%d s prima", "%d s antes", "За %d с", "%d सेकंड पहले", "ก่อน %d วินาที"],
        "1/100초 표시": ["Show Hundredths", "1/100秒を表示", "显示百分之一秒", "顯示百分之一秒", "Mostrar centésimas", "Afficher les centièmes", "Hundertstel anzeigen", "Mostra centesimi", "Mostrar centésimos", "Показывать сотые", "सेकंड का सौवाँ भाग दिखाएँ", "แสดงเสี้ยววินาที"],
        "1분 더": ["+1 Minute", "1分延長", "再加 1 分钟", "再加 1 分鐘", "+1 minuto", "+1 minute", "+1 Minute", "+1 minuto", "+1 minuto", "Ещё 1 минута", "+1 मिनट", "อีก 1 นาที"],
        "계속": ["Resume", "再開", "继续", "繼續", "Reanudar", "Reprendre", "Fortsetzen", "Riprendi", "Retomar", "Продолжить", "जारी रखें", "ทำต่อ"],
        "끄기": ["Stop", "停止", "停止", "停止", "Detener", "Arrêter", "Stopp", "Ferma", "Parar", "Стоп", "बंद करें", "หยุด"],
        "끝나기 전 알림": ["Alert Before End", "終了前の通知", "结束前提醒", "結束前提醒", "Aviso antes del final", "Alerte avant la fin", "Hinweis vor Ablauf", "Avviso prima della fine", "Aviso antes do fim", "Напоминание до конца", "समाप्ति से पहले सूचना", "เตือนก่อนหมดเวลา"],
        "끝나면 시계 깜빡임": ["Flash Clock When Done", "終了時に時計を点滅", "结束时时钟闪烁", "結束時時鐘閃爍", "Parpadear al terminar", "Clignoter à la fin", "Am Ende blinken", "Lampeggia alla fine", "Piscar ao terminar", "Мигать по окончании", "समाप्त होने पर घड़ी चमकाएँ", "กะพริบเมื่อหมดเวลา"],
        "끝난 뒤 초과 시간 표시": ["Count Overtime", "終了後の超過時間を表示", "显示超出时间", "顯示超出時間", "Mostrar tiempo excedido", "Afficher le dépassement", "Überzeit anzeigen", "Mostra tempo extra", "Mostrar tempo excedido", "Показывать перерасход", "अतिरिक्त समय दिखाएँ", "แสดงเวลาที่เกิน"],
        "끝날 때 소리": ["Sound When Done", "終了時のサウンド", "结束提示音", "結束提示音", "Sonido al terminar", "Son à la fin", "Ton am Ende", "Suono alla fine", "Som ao terminar", "Звук по окончании", "समाप्ति ध्वनि", "เสียงเมื่อหมดเวลา"],
        "디지털 알람": ["Digital Alarm", "デジタルアラーム", "数字闹钟", "數位鬧鐘", "Alarma digital", "Alarme numérique", "Digitaler Wecker", "Sveglia digitale", "Alarme digital", "Цифровой будильник", "डिजिटल अलार्म", "นาฬิกาปลุกดิจิทัล"],
        "LAP · 초기화 · 알림 끄기": ["LAP · Reset · Stop Alert", "LAP・リセット・通知停止", "LAP · 重置 · 关闭提醒", "LAP · 重設 · 關閉提醒", "LAP · Restablecer · Detener aviso", "LAP · Réinitialiser · Arrêter l’alerte", "LAP · Zurücksetzen · Alarm aus", "LAP · Azzera · Ferma avviso", "LAP · Zerar · Parar alerta", "LAP · Сброс · Выключить сигнал", "LAP · रीसेट · सूचना बंद", "LAP · รีเซ็ต · ปิดการเตือน"],
        "LAP 목록 표시": ["Show LAPs", "LAP一覧を表示", "显示 LAP 列表", "顯示 LAP 列表", "Mostrar lista de LAP", "Afficher la liste des LAP", "LAP-Liste anzeigen", "Mostra elenco LAP", "Mostrar lista de LAP", "Показывать список LAP", "LAP सूची दिखाएँ", "แสดงรายการ LAP"],
        "메뉴 막대": ["Menu Bar", "メニューバー", "菜单栏", "選單列", "Barra de menús", "Barre des menus", "Menüleiste", "Barra dei menu", "Barra de menus", "Строка меню", "मेनू बार", "แถบเมนู"],
        "메뉴 막대에 남은 시간 표시": ["Show Remaining Time in Menu Bar", "メニューバーに残り時間を表示", "在菜单栏显示剩余时间", "在選單列顯示剩餘時間", "Mostrar tiempo restante en la barra de menús", "Afficher le temps restant dans la barre des menus", "Restzeit in der Menüleiste anzeigen", "Mostra tempo rimanente nella barra dei menu", "Mostrar tempo restante na barra de menus", "Оставшееся время в строке меню", "मेनू बार में शेष समय दिखाएँ", "แสดงเวลาที่เหลือในแถบเมนู"],
        "모드": ["Mode", "モード", "模式", "模式", "Modo", "Mode", "Modus", "Modalità", "Modo", "Режим", "मोड", "โหมด"],
        "모드 바꾸기 (시계 · 타이머 · 스톱워치)": ["Switch Mode (Clock · Timer · Stopwatch)", "モード切替(時計・タイマー・ストップウォッチ)", "切换模式(时钟 · 计时器 · 秒表)", "切換模式(時鐘 · 計時器 · 碼錶)", "Cambiar modo (reloj · temporizador · cronómetro)", "Changer de mode (horloge · minuteur · chrono)", "Modus wechseln (Uhr · Timer · Stoppuhr)", "Cambia modalità (orologio · timer · cronometro)", "Trocar modo (relógio · timer · cronômetro)", "Сменить режим (часы · таймер · секундомер)", "मोड बदलें (घड़ी · टाइमर · स्टॉपवॉच)", "สลับโหมด (นาฬิกา · ตัวจับเวลา · นาฬิกาจับเวลา)"],
        "모든 LAP 복사": ["Copy All LAPs", "すべてのLAPをコピー", "复制所有 LAP", "拷貝所有 LAP", "Copiar todos los LAP", "Copier tous les LAP", "Alle LAP kopieren", "Copia tutti i LAP", "Copiar todos os LAP", "Копировать все LAP", "सभी LAP कॉपी करें", "คัดลอก LAP ทั้งหมด"],
        "미리 알림": ["Alert", "事前通知", "提前提醒", "提前提醒", "Aviso", "Alerte", "Hinweis", "Avviso", "Aviso", "Напоминание", "पूर्व सूचना", "เตือนล่วงหน้า"],
        "미리 알림 없음": ["No Early Alert", "事前通知なし", "无提前提醒", "無提前提醒", "Sin aviso previo", "Pas d’alerte", "Kein Hinweis", "Nessun avviso", "Sem aviso", "Без напоминания", "कोई पूर्व सूचना नहीं", "ไม่เตือนล่วงหน้า"],
        "벨": ["Bell", "ベル", "铃声", "鈴聲", "Campana", "Cloche", "Glocke", "Campana", "Sino", "Колокол", "घंटी", "กระดิ่ง"],
        "복사됨": ["Copied", "コピーしました", "已复制", "已拷貝", "Copiado", "Copié", "Kopiert", "Copiato", "Copiado", "Скопировано", "कॉपी हुआ", "คัดลอกแล้ว"],
        "부드럽게": ["Soft", "やわらか", "柔和", "柔和", "Suave", "Doux", "Sanft", "Morbido", "Suave", "Мягкий", "मृदु", "นุ่มนวล"],
        "소리 크기": ["Volume", "音量", "音量", "音量", "Volumen", "Volume", "Lautstärke", "Volume", "Volume", "Громкость", "वॉल्यूम", "ระดับเสียง"],
        "소리 반복 (최대 1분)": ["Repeat Sound (up to 1 min)", "サウンドを繰り返す(最大1分)", "重复声音(最长 1 分钟)", "重複聲音(最長 1 分鐘)", "Repetir sonido (hasta 1 min)", "Répéter le son (1 min max)", "Ton wiederholen (max. 1 Min.)", "Ripeti suono (max 1 min)", "Repetir som (até 1 min)", "Повторять звук (до 1 мин)", "ध्वनि दोहराएँ (अधिकतम 1 मिनट)", "เล่นเสียงซ้ำ (สูงสุด 1 นาที)"],
        "숫자만 쓰면 분, 1:30은 1분 30초": ["A plain number is minutes; 1:30 is 1 min 30 sec", "数字だけなら分、1:30は1分30秒", "纯数字为分钟,1:30 为 1 分 30 秒", "純數字為分鐘,1:30 為 1 分 30 秒", "Un número solo son minutos; 1:30 es 1 min 30 s", "Un nombre seul = minutes ; 1:30 = 1 min 30 s", "Nur Zahl = Minuten; 1:30 = 1 Min. 30 Sek.", "Solo numero = minuti; 1:30 = 1 min 30 s", "Só número = minutos; 1:30 = 1 min 30 s", "Число — минуты; 1:30 — 1 мин 30 с", "केवल संख्या = मिनट; 1:30 = 1 मिनट 30 सेकंड", "ตัวเลขอย่างเดียวคือนาที 1:30 คือ 1 นาที 30 วินาที"],
        "스톱워치": ["Stopwatch", "ストップウォッチ", "秒表", "碼錶", "Cronómetro", "Chronomètre", "Stoppuhr", "Cronometro", "Cronômetro", "Секундомер", "स्टॉपवॉच", "นาฬิกาจับเวลา"],
        "시간 끝": ["Time Up", "時間です", "时间到", "時間到", "Tiempo", "Terminé", "Zeit um", "Tempo scaduto", "Tempo esgotado", "Время вышло", "समय समाप्त", "หมดเวลา"],
        "시계": ["Clock", "時計", "时钟", "時鐘", "Reloj", "Horloge", "Uhr", "Orologio", "Relógio", "Часы", "घड़ी", "นาฬิกา"],
        "시스템 기본": ["System Default", "システム標準", "系统默认", "系統預設", "Predeterminado del sistema", "Son système", "Systemton", "Predefinito di sistema", "Padrão do sistema", "Системный", "सिस्टम डिफ़ॉल्ट", "ค่าเริ่มต้นของระบบ"],
        "시작": ["Start", "開始", "开始", "開始", "Iniciar", "Démarrer", "Start", "Avvia", "Iniciar", "Старт", "शुरू करें", "เริ่ม"],
        "시작 / 일시정지": ["Start / Pause", "開始/一時停止", "开始/暂停", "開始/暫停", "Iniciar / Pausar", "Démarrer / Pause", "Start / Pause", "Avvia / Pausa", "Iniciar / Pausar", "Старт / Пауза", "शुरू / रोकें", "เริ่ม / หยุดชั่วคราว"],
        "알 수 없는 형식": ["Unrecognized format", "認識できない形式", "无法识别的格式", "無法辨識的格式", "Formato no reconocido", "Format non reconnu", "Unbekanntes Format", "Formato non riconosciuto", "Formato não reconhecido", "Неизвестный формат", "अपरिचित प्रारूप", "รูปแบบไม่ถูกต้อง"],
        "알림 끄기": ["Stop Alert", "通知を止める", "关闭提醒", "關閉提醒", "Detener aviso", "Arrêter l’alerte", "Alarm aus", "Ferma avviso", "Parar alerta", "Выключить сигнал", "सूचना बंद करें", "ปิดการเตือน"],
        "알림 센터에 알림": ["Notification Center", "通知センターに通知", "通知中心提醒", "通知中心提醒", "Centro de notificaciones", "Centre de notifications", "Mitteilungszentrale", "Centro notifiche", "Central de notificações", "Центр уведомлений", "सूचना केंद्र", "ศูนย์การแจ้งเตือน"],
        "없음": ["None", "なし", "无", "無", "Ninguno", "Aucun", "Kein", "Nessuno", "Nenhum", "Нет", "कोई नहीं", "ไม่มี"],
        "예: 5, 1:30, 1h30, 2d3h": ["e.g. 5, 1:30, 1h30, 2d3h", "例: 5, 1:30, 1h30, 2d3h", "例如 5, 1:30, 1h30, 2d3h", "例如 5, 1:30, 1h30, 2d3h", "p. ej. 5, 1:30, 1h30, 2d3h", "ex. 5, 1:30, 1h30, 2d3h", "z. B. 5, 1:30, 1h30, 2d3h", "es. 5, 1:30, 1h30, 2d3h", "ex.: 5, 1:30, 1h30, 2d3h", "напр. 5, 1:30, 1h30, 2d3h", "उदा. 5, 1:30, 1h30, 2d3h", "เช่น 5, 1:30, 1h30, 2d3h"],
        "일시 정지": ["Pause", "一時停止する", "暂停", "暫停", "Pausar", "Mettre en pause", "Anhalten", "Metti in pausa", "Pausar", "Приостановить", "रोकें", "หยุดชั่วคราว"],
        "일시정지": ["Paused", "一時停止", "已暂停", "已暫停", "En pausa", "En pause", "Pausiert", "In pausa", "Pausado", "Пауза", "रुका हुआ", "หยุดชั่วคราว"],
        "종료": ["End", "終了", "结束", "結束", "Fin", "Fin", "Ende", "Fine", "Fim", "Конец", "समाप्ति", "สิ้นสุด"],
        "차임": ["Chime", "チャイム", "钟声", "鐘聲", "Carillón", "Carillon", "Gong", "Rintocco", "Carrilhão", "Перезвон", "झंकार", "เสียงระฆัง"],
        "초과": ["Over", "超過", "超时", "超時", "Excedido", "Dépassé", "Über", "Oltre", "Excedido", "Сверх", "अतिरिक्त", "เกินเวลา"],
        "초기화": ["Reset", "リセット", "重置", "重設", "Restablecer", "Réinitialiser", "Zurücksetzen", "Azzera", "Zerar", "Сброс", "रीसेट", "รีเซ็ต"],
        "최근": ["Recent", "最近", "最近", "最近", "Recientes", "Récents", "Zuletzt", "Recenti", "Recentes", "Недавние", "हाल के", "ล่าสุด"],
        "최대 99일 23:59:59까지. 숫자만 쓰면 분, 1:30은 1분 30초입니다.": ["Up to 99 days 23:59:59. A plain number is minutes; 1:30 is 1 min 30 sec.", "最大99日23:59:59まで。数字だけなら分、1:30は1分30秒です。", "最长 99 天 23:59:59。纯数字为分钟,1:30 为 1 分 30 秒。", "最長 99 天 23:59:59。純數字為分鐘,1:30 為 1 分 30 秒。", "Hasta 99 días 23:59:59. Un número solo son minutos; 1:30 es 1 min 30 s.", "Jusqu’à 99 jours 23:59:59. Un nombre seul = minutes ; 1:30 = 1 min 30 s.", "Bis 99 Tage 23:59:59. Nur Zahl = Minuten; 1:30 = 1 Min. 30 Sek.", "Fino a 99 giorni 23:59:59. Solo numero = minuti; 1:30 = 1 min 30 s.", "Até 99 dias 23:59:59. Só número = minutos; 1:30 = 1 min 30 s.", "До 99 дней 23:59:59. Число — минуты; 1:30 — 1 мин 30 с.", "अधिकतम 99 दिन 23:59:59। केवल संख्या = मिनट; 1:30 = 1 मिनट 30 सेकंड।", "สูงสุด 99 วัน 23:59:59 ตัวเลขอย่างเดียวคือนาที 1:30 คือ 1 นาที 30 วินาที"],
        "추가": ["Add", "追加", "添加", "加入", "Añadir", "Ajouter", "Hinzufügen", "Aggiungi", "Adicionar", "Добавить", "जोड़ें", "เพิ่ม"],
        "취소": ["Cancel", "キャンセル", "取消", "取消", "Cancelar", "Annuler", "Abbrechen", "Annulla", "Cancelar", "Отмена", "रद्द करें", "ยกเลิก"],
        "타이머": ["Timer", "タイマー", "计时器", "計時器", "Temporizador", "Minuteur", "Timer", "Timer", "Timer", "Таймер", "टाइमर", "ตัวจับเวลา"],
        "타이머 끝": ["Timer Done", "タイマー終了", "计时结束", "計時結束", "Temporizador terminado", "Minuteur terminé", "Timer abgelaufen", "Timer terminato", "Timer encerrado", "Таймер завершён", "टाइमर पूरा", "หมดเวลาแล้ว"],
        "타이머 설정…": ["Set Timer…", "タイマーを設定…", "设置计时器…", "設定計時器…", "Configurar temporizador…", "Régler le minuteur…", "Timer stellen …", "Imposta timer…", "Definir timer…", "Задать таймер…", "टाइमर सेट करें…", "ตั้งตัวจับเวลา…"],
        "타이머 시간보다 긴 미리 알림은 건너뜁니다. 끝난 알림은 시계 클릭이나 ⌥⌘E로 끕니다.": ["Alerts longer than the timer are skipped. Click the clock or press ⌥⌘E to stop the end alert.", "タイマーより長い事前通知はスキップします。終了の通知は時計をクリックするか⌥⌘Eで止めます。", "超过计时时长的提前提醒会跳过。点按时钟或按 ⌥⌘E 关闭结束提醒。", "超過計時長度的提前提醒會略過。按一下時鐘或按 ⌥⌘E 關閉結束提醒。", "Se omiten los avisos más largos que el temporizador. Haz clic en el reloj o pulsa ⌥⌘E para detener el aviso final.", "Les alertes plus longues que le minuteur sont ignorées. Cliquez sur l’horloge ou appuyez sur ⌥⌘E pour arrêter l’alerte.", "Hinweise länger als der Timer werden übersprungen. Uhr klicken oder ⌥⌘E drücken, um den Alarm zu beenden.", "Gli avvisi più lunghi del timer vengono saltati. Fai clic sull’orologio o premi ⌥⌘E per fermare l’avviso.", "Avisos maiores que o timer são ignorados. Clique no relógio ou pressione ⌥⌘E para parar o alerta.", "Напоминания дольше таймера пропускаются. Нажмите на часы или ⌥⌘E, чтобы выключить сигнал.", "टाइमर से लंबी पूर्व सूचनाएँ छोड़ दी जाती हैं। समाप्ति सूचना बंद करने के लिए घड़ी पर क्लिक करें या ⌥⌘E दबाएँ।", "การเตือนที่นานกว่าตัวจับเวลาจะถูกข้าม คลิกนาฬิกาหรือกด ⌥⌘E เพื่อปิดการเตือน"],
        "타이머·스톱워치: 시작/일시정지": ["Timer · Stopwatch: Start/Pause", "タイマー・ストップウォッチ: 開始/一時停止", "计时器 · 秒表:开始/暂停", "計時器 · 碼錶:開始/暫停", "Temporizador · cronómetro: iniciar/pausar", "Minuteur · chrono : démarrer/pause", "Timer · Stoppuhr: Start/Pause", "Timer · cronometro: avvia/pausa", "Timer · cronômetro: iniciar/pausar", "Таймер · секундомер: старт/пауза", "टाइमर · स्टॉपवॉच: शुरू/रोकें", "ตัวจับเวลา · นาฬิกาจับเวลา: เริ่ม/หยุด"],
        "타이머가 끝났습니다.": ["timer is done.", "のタイマーが終了しました。", "计时已结束。", "計時已結束。", ": el temporizador terminó.", ": minuteur terminé.", "Timer ist abgelaufen.", ": timer terminato.", ": timer encerrado.", ": таймер завершён.", "का टाइमर पूरा हुआ।", "หมดเวลาแล้ว"],
        "프리셋": ["Presets", "プリセット", "预设", "預設組", "Preajustes", "Préréglages", "Voreinstellungen", "Preimpostazioni", "Predefinições", "Шаблоны", "प्रीसेट", "ค่าที่ตั้งไว้"],

        // 편집 메뉴
        "편집": ["Edit", "編集", "编辑", "編輯", "Edición", "Édition", "Bearbeiten", "Modifica", "Editar", "Правка", "संपादन", "แก้ไข"],
        "실행 취소": ["Undo", "取り消す", "撤销", "還原", "Deshacer", "Annuler", "Widerrufen", "Annulla", "Desfazer", "Отменить", "पूर्ववत करें", "เลิกทำ"],
        "실행 복귀": ["Redo", "やり直す", "重做", "重做", "Rehacer", "Rétablir", "Wiederholen", "Ripristina", "Refazer", "Повторить", "फिर से करें", "ทำซ้ำ"],
        "오려두기": ["Cut", "カット", "剪切", "剪下", "Cortar", "Couper", "Ausschneiden", "Taglia", "Recortar", "Вырезать", "कट करें", "ตัด"],
        "복사하기": ["Copy", "コピー", "拷贝", "拷貝", "Copiar", "Copier", "Kopieren", "Copia", "Copiar", "Скопировать", "कॉपी करें", "คัดลอก"],
        "붙여넣기": ["Paste", "ペースト", "粘贴", "貼上", "Pegar", "Coller", "Einsetzen", "Incolla", "Colar", "Вставить", "पेस्ट करें", "วาง"],
        "전체 선택": ["Select All", "すべてを選択", "全选", "全選", "Seleccionar todo", "Tout sélectionner", "Alles auswählen", "Seleziona tutto", "Selecionar tudo", "Выбрать все", "सभी चुनें", "เลือกทั้งหมด"],
        // 일정
        "일정": ["Events", "予定", "日程", "行程", "Eventos", "Événements", "Termine", "Eventi", "Eventos", "События", "कार्यक्रम", "กิจกรรม"],
        "다음 일정": ["Next Event", "次の予定", "下一个日程", "下一個行程", "Próximo evento", "Prochain événement", "Nächster Termin", "Prossimo evento", "Próximo evento", "Следующее событие", "अगला कार्यक्रम", "กิจกรรมถัดไป"],
        "시계 아래 일정 입력란": ["Event Field Below Clock", "時計の下に予定入力欄", "时钟下方的日程输入栏", "時鐘下方的行程輸入欄", "Campo de evento bajo el reloj", "Champ d’événement sous l’horloge", "Terminfeld unter der Uhr", "Campo evento sotto l’orologio", "Campo de evento abaixo do relógio", "Поле события под часами", "घड़ी के नीचे कार्यक्रम फ़ील्ड", "ช่องเพิ่มกิจกรรมใต้นาฬิกา"],
        "일정 적기…": ["Add Event…", "予定を書く…", "写日程…", "寫行程…", "Añadir evento…", "Ajouter un événement…", "Termin eintragen …", "Aggiungi evento…", "Adicionar evento…", "Добавить событие…", "कार्यक्रम जोड़ें…", "เพิ่มกิจกรรม…"],
        "다음": ["Next", "次", "下一个", "下一個", "Próximo", "Ensuite", "Nächster", "Prossimo", "Próximo", "Далее", "अगला", "ถัดไป"],
        "지금": ["Now", "今", "现在", "現在", "Ahora", "Maintenant", "Jetzt", "Adesso", "Agora", "Сейчас", "अभी", "ตอนนี้"],
        "%@ 후": ["in %@", "%@後", "%@后", "%@後", "en %@", "dans %@", "in %@", "tra %@", "em %@", "через %@", "%@ में", "ใน %@"],
        "제목 없는 일정": ["Untitled event", "タイトルなし", "无标题日程", "無標題行程", "Evento sin título", "Sans titre", "Ohne Titel", "Senza titolo", "Sem título", "Без названия", "बिना शीर्षक", "ไม่มีชื่อ"],
        "오늘": ["Today", "今日", "今天", "今天", "Hoy", "Aujourd’hui", "Heute", "Oggi", "Hoje", "Сегодня", "आज", "วันนี้"],
        "내일": ["Tomorrow", "明日", "明天", "明天", "Mañana", "Demain", "Morgen", "Domani", "Amanhã", "Завтра", "कल", "พรุ่งนี้"],
        "모레": ["Day after tomorrow", "明後日", "后天", "後天", "Pasado mañana", "Après-demain", "Übermorgen", "Dopodomani", "Depois de amanhã", "Послезавтра", "परसों", "มะรืนนี้"],
        "예: 16:00 세미나, 12/20 9:30 회의": ["e.g. 16:00 Seminar, 12/20 9:30 Meeting", "例: 16:00 セミナー, 12/20 9:30 会議", "例如 16:00 研讨会, 12/20 9:30 会议", "例如 16:00 研討會, 12/20 9:30 會議", "p. ej. 16:00 Seminario, 12/20 9:30 Reunión", "ex. 16:00 Séminaire, 12/20 9:30 Réunion", "z. B. 16:00 Seminar, 12/20 9:30 Meeting", "es. 16:00 Seminario, 12/20 9:30 Riunione", "ex.: 16:00 Seminário, 12/20 9:30 Reunião", "напр. 16:00 Семинар, 12/20 9:30 Встреча", "उदा. 16:00 सेमिनार, 12/20 9:30 बैठक", "เช่น 16:00 สัมมนา, 12/20 9:30 ประชุม"],
        "시각과 이름을 적으세요. 날짜가 없으면 오늘, 지난 시각이면 내일입니다.": ["Enter a time and a name. Without a date it’s today, or tomorrow if the time has passed.", "時刻と名前を入力します。日付がなければ今日、過ぎた時刻なら明日です。", "输入时间和名称。没有日期则为今天，时间已过则为明天。", "輸入時間和名稱。沒有日期則為今天，時間已過則為明天。", "Escribe una hora y un nombre. Sin fecha será hoy, o mañana si la hora ya pasó.", "Saisissez une heure et un nom. Sans date : aujourd’hui, ou demain si l’heure est passée.", "Uhrzeit und Namen eingeben. Ohne Datum gilt heute, bei vergangener Uhrzeit morgen.", "Scrivi un orario e un nome. Senza data è oggi, o domani se l’orario è passato.", "Digite um horário e um nome. Sem data é hoje, ou amanhã se o horário já passou.", "Введите время и название. Без даты — сегодня, а если время прошло — завтра.", "समय और नाम लिखें। तारीख न हो तो आज, समय बीत चुका हो तो कल।", "ใส่เวลาและชื่อ ถ้าไม่มีวันที่จะเป็นวันนี้ หรือพรุ่งนี้ถ้าเลยเวลาแล้ว"],
        "예: 오후 3시에 선우와 회의": ["e.g. Meeting with Sam at 3 PM", "例: 16:00 セミナー, 12/20 9:30 会議", "例如 16:00 研讨会, 12/20 9:30 会议", "例如 16:00 研討會, 12/20 9:30 會議", "p. ej. 16:00 Seminario, 12/20 9:30 Reunión", "ex. 16:00 Séminaire, 12/20 9:30 Réunion", "z. B. 16:00 Seminar, 12/20 9:30 Meeting", "es. 16:00 Seminario, 12/20 9:30 Riunione", "ex.: 16:00 Seminário, 12/20 9:30 Reunião", "напр. 16:00 Семинар, 12/20 9:30 Встреча", "उदा. 16:00 सेमिनार, 12/20 9:30 बैठक", "เช่น 16:00 สัมมนา, 12/20 9:30 ประชุม"],
        "반복 일정은 아직 지원하지 않습니다.": ["Repeating events aren’t supported yet.", "繰り返しの予定にはまだ対応していません。", "暂不支持重复日程。", "暫不支援重複行程。", "Aún no se admiten eventos repetidos.", "Les événements récurrents ne sont pas encore pris en charge.", "Wiederkehrende Termine werden noch nicht unterstützt.", "Gli eventi ricorrenti non sono ancora supportati.", "Eventos recorrentes ainda não são compatíveis.", "Повторяющиеся события пока не поддерживаются.", "दोहराए जाने वाले कार्यक्रम अभी समर्थित नहीं हैं।", "ยังไม่รองรับกิจกรรมที่เกิดซ้ำ"],
        "시각과 이름이 모두 필요합니다.": ["Both a time and a name are needed.", "時刻と名前の両方が必要です。", "需要同时填写时间和名称。", "需要同時填寫時間和名稱。", "Hacen falta una hora y un nombre.", "Il faut une heure et un nom.", "Uhrzeit und Name werden benötigt.", "Servono un orario e un nome.", "É preciso um horário e um nome.", "Нужны и время, и название.", "समय और नाम दोनों चाहिए।", "ต้องมีทั้งเวลาและชื่อ"],
        "삭제": ["Delete", "削除", "删除", "刪除", "Eliminar", "Supprimer", "Löschen", "Elimina", "Excluir", "Удалить", "हटाएँ", "ลบ"],
        "이후": ["Later", "以降", "之后", "之後", "Después", "Plus tard", "Später", "Più avanti", "Depois", "Позже", "बाद में", "ภายหลัง"],
        "오늘 일정이 없습니다": ["No events today", "今日の予定はありません", "今天没有日程", "今天沒有行程", "No hay eventos hoy", "Aucun événement aujourd’hui", "Heute keine Termine", "Nessun evento oggi", "Nenhum evento hoje", "Сегодня событий нет", "आज कोई कार्यक्रम नहीं", "ไม่มีกิจกรรมวันนี้"],
        "지남": ["Past", "終了", "已过", "已過", "Pasado", "Passé", "Vorbei", "Passato", "Passado", "Прошло", "बीत गया", "ผ่านแล้ว"],
        "되돌리기": ["Undo", "元に戻す", "撤销", "還原", "Deshacer", "Annuler", "Widerrufen", "Annulla", "Desfazer", "Вернуть", "वापस लाएँ", "เลิกทำ"],
        "‘%@’ 지움": ["Deleted “%@”", "「%@」を削除しました", "已删除“%@”", "已刪除「%@」", "«%@» eliminado", "« %@ » supprimé", "„%@“ gelöscht", "“%@” eliminato", "“%@” excluído", "«%@» удалено", "“%@” हटाया गया", "ลบ “%@” แล้ว"],
        "오늘 일정 보기": ["Show Today’s Events", "今日の予定を表示", "显示今天的日程", "顯示今天的行程", "Mostrar los eventos de hoy", "Afficher les événements du jour", "Heutige Termine anzeigen", "Mostra gli eventi di oggi", "Mostrar eventos de hoje", "Показать события на сегодня", "आज के कार्यक्रम दिखाएँ", "แสดงกิจกรรมวันนี้"],
        "오늘 일정 닫기": ["Hide Today’s Events", "今日の予定を閉じる", "隐藏今天的日程", "隱藏今天的行程", "Ocultar los eventos de hoy", "Masquer les événements du jour", "Heutige Termine ausblenden", "Nascondi gli eventi di oggi", "Ocultar eventos de hoje", "Скрыть события на сегодня", "आज के कार्यक्रम छिपाएँ", "ซ่อนกิจกรรมวันนี้"],
        "캘린더에서 열기": ["Open in Calendar", "カレンダーで開く", "在日历中打开", "在行事曆中打開", "Abrir en Calendario", "Ouvrir dans Calendrier", "In Kalender öffnen", "Apri in Calendario", "Abrir no Calendário", "Открыть в Календаре", "कैलेंडर में खोलें", "เปิดในปฏิทิน"],
        "수정": ["Edit", "編集", "编辑", "編輯", "Editar", "Modifier", "Bearbeiten", "Modifica", "Editar", "Изменить", "बदलें", "แก้ไข"],
        "수정 중": ["Editing", "編集中", "编辑中", "編輯中", "Editando", "Modification", "Wird bearbeitet", "In modifica", "Editando", "Изменение", "बदल रहे हैं", "กำลังแก้ไข"],
        "회의": ["Meeting", "会議", "会议", "會議", "Reunión", "Réunion", "Besprechung", "Riunione", "Reunião", "Встреча", "मीटिंग", "ประชุม"],
        "점심 약속": ["Lunch", "ランチ", "午餐", "午餐", "Comida", "Déjeuner", "Mittagessen", "Pranzo", "Almoço", "Обед", "लंच", "มื้อเที่ยง"],
        "저녁 약속": ["Dinner", "夕食", "晚餐", "晚餐", "Cena", "Dîner", "Abendessen", "Cena", "Jantar", "Ужин", "डिनर", "มื้อเย็น"],
        "병원": ["Doctor", "病院", "看病", "看診", "Médico", "Médecin", "Arzt", "Medico", "Médico", "Врач", "डॉक्टर", "พบแพทย์"],
        "운동": ["Workout", "運動", "健身", "運動", "Ejercicio", "Sport", "Sport", "Allenamento", "Treino", "Тренировка", "व्यायाम", "ออกกำลังกาย"],
        "통화": ["Call", "電話", "通话", "通話", "Llamada", "Appel", "Anruf", "Chiamata", "Ligação", "Звонок", "कॉल", "โทรคุย"],
        "%@ 남음": ["%@ left", "残り%@", "还剩 %@", "還剩 %@", "quedan %@", "reste %@", "noch %@", "restano %@", "faltam %@", "осталось %@", "%@ शेष", "เหลือ %@"],
        "진행 중인 일정의 남은 시간 표시": ["Show Time Left in Current Event", "進行中の予定の残り時間を表示", "显示进行中日程的剩余时间", "顯示進行中行程的剩餘時間", "Mostrar tiempo restante del evento actual", "Afficher le temps restant de l’événement en cours", "Restzeit des laufenden Termins anzeigen", "Mostra tempo rimanente dell’evento in corso", "Mostrar tempo restante do evento atual", "Показывать, сколько осталось до конца события", "चालू कार्यक्रम का शेष समय दिखाएँ", "แสดงเวลาที่เหลือของกิจกรรมปัจจุบัน"],
        "남은 시간 형식": ["Time Left Format", "残り時間の形式", "剩余时间格式", "剩餘時間格式", "Formato del tiempo restante", "Format du temps restant", "Format der Restzeit", "Formato tempo rimanente", "Formato do tempo restante", "Формат оставшегося времени", "शेष समय का प्रारूप", "รูปแบบเวลาที่เหลือ"],
        "남은 시간에 초 표시": ["Show Seconds in Time Left", "残り時間に秒を表示", "剩余时间显示秒", "剩餘時間顯示秒", "Mostrar segundos en el tiempo restante", "Afficher les secondes du temps restant", "Sekunden in der Restzeit anzeigen", "Mostra i secondi nel tempo rimanente", "Mostrar segundos no tempo restante", "Показывать секунды в оставшемся времени", "शेष समय में सेकंड दिखाएँ", "แสดงวินาทีในเวลาที่เหลือ"],
        "시계에 다음 일정 표시": ["Show Next Event on Clock", "時計に次の予定を表示", "在时钟上显示下一个日程", "在時鐘上顯示下一個行程", "Mostrar el próximo evento en el reloj", "Afficher le prochain événement", "Nächsten Termin auf der Uhr anzeigen", "Mostra il prossimo evento", "Mostrar o próximo evento no relógio", "Показывать следующее событие", "घड़ी पर अगला कार्यक्रम दिखाएँ", "แสดงกิจกรรมถัดไปบนนาฬิกา"],
        "24시간 안에 시작하는 가장 가까운 일정 하나를 시계 아래에 표시합니다.": ["Shows the nearest event starting within 24 hours below the clock.", "24時間以内に始まる最も近い予定を時計の下に1件表示します。", "在时钟下方显示 24 小时内最近的一个日程。", "在時鐘下方顯示 24 小時內最近的一個行程。", "Muestra bajo el reloj el evento más próximo de las siguientes 24 horas.", "Affiche sous l’horloge l’événement le plus proche des prochaines 24 heures.", "Zeigt unter der Uhr den nächsten Termin der kommenden 24 Stunden.", "Mostra sotto l’orologio l’evento più vicino delle prossime 24 ore.", "Mostra abaixo do relógio o evento mais próximo das próximas 24 horas.", "Показывает под часами ближайшее событие в течение 24 часов.", "घड़ी के नीचे अगले 24 घंटों का सबसे नज़दीकी कार्यक्रम दिखाता है।", "แสดงกิจกรรมที่ใกล้ที่สุดภายใน 24 ชั่วโมงใต้นาฬิกา"],
        "직접 적은 일정": ["Your Events", "自分で書いた予定", "自己写的日程", "自己寫的行程", "Tus eventos", "Vos événements", "Eigene Termine", "I tuoi eventi", "Seus eventos", "Мои события", "आपके कार्यक्रम", "กิจกรรมของคุณ"],
        "Mac 캘린더 일정 가져오기": ["Use Mac Calendar Events", "Macのカレンダーの予定を使う", "使用 Mac 日历中的日程", "使用 Mac 行事曆中的行程", "Usar eventos del Calendario del Mac", "Utiliser le calendrier du Mac", "Termine aus dem Mac-Kalender verwenden", "Usa gli eventi del Calendario del Mac", "Usar eventos do Calendário do Mac", "Брать события из Календаря Mac", "Mac कैलेंडर के कार्यक्रम लें", "ใช้กิจกรรมจากปฏิทินของ Mac"],
        "캘린더 접근이 꺼져 있습니다.": ["Calendar access is off.", "カレンダーへのアクセスがオフです。", "日历访问权限已关闭。", "行事曆取用權限已關閉。", "El acceso al calendario está desactivado.", "L’accès au calendrier est désactivé.", "Der Kalenderzugriff ist ausgeschaltet.", "L’accesso al calendario è disattivato.", "O acesso ao calendário está desativado.", "Доступ к календарю выключен.", "कैलेंडर एक्सेस बंद है।", "ปิดการเข้าถึงปฏิทินอยู่"],
        "권한 설정 열기": ["Open Privacy Settings", "権限の設定を開く", "打开权限设置", "打開權限設定", "Abrir ajustes de privacidad", "Ouvrir les réglages", "Einstellungen öffnen", "Apri impostazioni privacy", "Abrir ajustes de privacidade", "Открыть настройки", "सेटिंग्स खोलें", "เปิดการตั้งค่าสิทธิ์"],
        "Google 캘린더": ["Google Calendar", "Googleカレンダー", "Google 日历", "Google 日曆", "Google Calendar", "Google Agenda", "Google Kalender", "Google Calendar", "Google Agenda", "Google Календарь", "Google कैलेंडर", "Google ปฏิทิน"],
        "계정 추가…": ["Add Account…", "アカウントを追加…", "添加账户…", "加入帳號…", "Añadir cuenta…", "Ajouter un compte…", "Account hinzufügen …", "Aggiungi account…", "Adicionar conta…", "Добавить аккаунт…", "खाता जोड़ें…", "เพิ่มบัญชี…"],
        "캘린더": ["Calendar", "カレンダー", "日历", "行事曆", "Calendario", "Calendrier", "Kalender", "Calendario", "Calendário", "Календарь", "कैलेंडर", "ปฏิทิน"],
        "Google 계정을 Mac에 추가하고 캘린더를 켜면 여기에도 나옵니다. 일정은 이 Mac에서 읽기만 하고 다른 곳으로 보내지 않습니다.": ["Add your Google account to this Mac and turn on Calendars to see it here. Events are only read on this Mac and never sent anywhere.", "GoogleアカウントをMacに追加してカレンダーをオンにすると、ここにも表示されます。予定はこのMacで読み取るだけで、外部には送信しません。", "将 Google 账户添加到 Mac 并打开日历后会显示在这里。日程仅在本机读取，不会发送到其他地方。", "將 Google 帳號加入 Mac 並打開行事曆後會顯示在這裡。行程僅在本機讀取，不會傳送到其他地方。", "Añade tu cuenta de Google al Mac y activa Calendarios para verla aquí. Los eventos solo se leen en este Mac y no se envían a ningún sitio.", "Ajoutez votre compte Google au Mac et activez Calendriers pour le voir ici. Les événements sont seulement lus sur ce Mac et ne sont envoyés nulle part.", "Füge deinen Google-Account zum Mac hinzu und aktiviere Kalender. Termine werden nur auf diesem Mac gelesen und nirgendwohin gesendet.", "Aggiungi l’account Google al Mac e attiva Calendari per vederlo qui. Gli eventi vengono solo letti su questo Mac e non inviati altrove.", "Adicione sua conta Google ao Mac e ative Calendários para vê-la aqui. Os eventos são apenas lidos neste Mac e não são enviados a lugar nenhum.", "Добавьте аккаунт Google на Mac и включите Календари. События только читаются на этом Mac и никуда не отправляются.", "अपना Google खाता Mac में जोड़ें और कैलेंडर चालू करें। कार्यक्रम केवल इसी Mac पर पढ़े जाते हैं, कहीं भेजे नहीं जाते।", "เพิ่มบัญชี Google ใน Mac และเปิดปฏิทินเพื่อให้แสดงที่นี่ กิจกรรมจะถูกอ่านบน Mac เครื่องนี้เท่านั้นและไม่ส่งไปที่อื่น"],
        "예: 16:00 세미나, 20/12 9:30 회의": ["e.g. 16:00 Seminar, 20/12 9:30 Meeting", "例: 16:00 セミナー, 20/12 9:30 会議", "例如 16:00 研讨会, 20/12 9:30 会议", "例如 16:00 研討會, 20/12 9:30 會議", "p. ej. 16:00 Seminario, 20/12 9:30 Reunión", "ex. 16:00 Séminaire, 20/12 9:30 Réunion", "z. B. 16:00 Seminar, 20/12 9:30 Meeting", "es. 16:00 Seminario, 20/12 9:30 Riunione", "ex.: 16:00 Seminário, 20/12 9:30 Reunião", "напр. 16:00 Семинар, 20/12 9:30 Встреча", "उदा. 16:00 सेमिनार, 20/12 9:30 बैठक", "เช่น 16:00 สัมมนา, 20/12 9:30 ประชุม"],
    ]
}
