enum FeedbackText: Int, CaseIterable {
    case intro, email, invalidEmail
    case message, placeholder, invalidMessage
    case environment, environmentHint, privacy
    case send, sending, retry
    case received, receivedHint, receipt
    case unconfirmed, busy, conflict, rejected, unavailable
    case attachments, addAttachments, removeAttachment, attachmentLimits, readingAttachments
    case attachmentCount, attachmentSize, attachmentTotal, attachmentName
    case attachmentType, attachmentEmpty, attachmentRead, attachmentContent

    case discardOnQuit

    static func attachmentMessage(for issue: SparkleFeedbackClient.AttachmentIssue) -> Self {
        switch issue {
        case .tooManyFiles: .attachmentCount
        case .fileTooLarge: .attachmentSize
        case .totalTooLarge: .attachmentTotal
        case .invalidFilename: .attachmentName
        case .unsupportedType: .attachmentType
        case .emptyFile: .attachmentEmpty
        case .unreadableFile: .attachmentRead
        case .invalidContent: .attachmentContent
        }
    }

    var text: String {
        let language = Localization.effectiveLanguage(Localization.language)
        return Self.translations[language]?[rawValue] ?? Self.translations["en"]![rawValue]
    }

    // Each row follows the order of the cases above.
    static let translations: [String: [String]] = [
        "zh-Hans": [
            "告诉我们遇到的问题，或分享你的改进建议。", "联系邮箱", "请输入有效的联系邮箱。",
            "问题或建议", "发生了什么？如果能复现，可以附上操作步骤。", "请输入 1 至 4,000 个有效字符。",
            "附带环境信息", "可选 · 系统与应用版本、架构、系统首选语言",
            "发送时会提交邮箱、正文、所选附件和环境信息。剪贴板资料库留在本机。",
            "发送反馈", "正在发送…", "重试",
            "反馈已收到", "谢谢你的反馈。后续沟通时可提供下方编号。", "反馈编号",
            "暂未收到回执。请检查网络后重试。", "反馈服务暂时繁忙，请稍后重试。",
            "提交编号发生冲突，请再次发送。", "提交未获接受。请核对填写内容后重试。", "暂时无法提交反馈，请稍后再试。",
            "附件（可选）", "添加附件", "移除附件", "最多 5 个 · 每个 10 MiB · 合计 20 MiB", "正在读取附件…",
            "最多可选择 5 个附件。", "单个附件最多 10 MiB。", "附件合计最多 20 MiB。",
            "附件名称过长或包含无效字符，请重命名后选择。", "请选择图片、PDF、TXT、LOG、MP4 或 MOV 文件。",
            "请选择非空附件。", "无法读取附件，请重新选择。", "附件格式无效或文件已损坏，请重新导出后选择。",
            "退出 SparkleCopy 并丢弃未发送的反馈？"
        ],
        "zh-Hant": [
            "告訴我們遇到的問題，或分享你的改進建議。", "聯絡信箱", "請輸入有效的聯絡信箱。",
            "問題或建議", "發生了什麼事？如果可以重現，請附上操作步驟。", "請輸入 1 至 4,000 個有效字元。",
            "附上環境資訊", "選填 · 系統與 App 版本、架構、系統偏好的語言",
            "傳送時會提交信箱、正文、所選附件和環境資訊。剪貼簿資料庫留在這部 Mac。",
            "傳送回饋", "傳送中…", "重試",
            "已收到回饋", "感謝你的回饋。後續聯繫時可提供下方編號。", "回饋編號",
            "尚未收到確認。請檢查網路後重試。", "回饋服務暫時忙碌，請稍後重試。",
            "提交編號發生衝突，請再次傳送。", "提交未獲接受。請檢查填寫內容後重試。", "暫時無法提交回饋，請稍後再試。",
            "附件（選填）", "加入附件", "移除附件", "最多 5 個 · 每個 10 MiB · 合計 20 MiB", "正在讀取附件…",
            "最多可選擇 5 個附件。", "單一附件最多 10 MiB。", "附件合計最多 20 MiB。",
            "附件名稱過長或包含無效字元，請重新命名後選取。", "請選擇圖片、PDF、TXT、LOG、MP4 或 MOV 檔案。",
            "請選擇非空的附件。", "無法讀取附件，請重新選擇。", "附件格式無效或檔案已損毀，請重新匯出後選取。",
            "結束 SparkleCopy 並捨棄尚未送出的意見回饋？"
        ],
        "en": [
            "Tell us what happened or share a suggestion.", "Contact email", "Enter a valid contact email.",
            "Issue or suggestion", "What happened? Include the steps to reproduce it if you can.", "Enter 1 to 4,000 valid characters.",
            "Include environment details", "Optional · OS and app versions, architecture, preferred system language",
            "Sending shares your email, message, selected attachments and environment details. Your clipboard library stays on this Mac.",
            "Send feedback", "Sending…", "Retry",
            "Feedback received", "Thanks for your feedback. Use the number below if you follow up.", "Feedback ID",
            "No receipt yet. Check your connection and retry.", "The feedback service is busy. Try again later.",
            "The submission ID conflicted. Send your feedback again.", "The submission was rejected. Check your entries and retry.",
            "Feedback is temporarily unavailable. Try again later.",
            "Attachments (optional)", "Add attachments", "Remove attachment", "Up to 5 files · 10 MiB each · 20 MiB total", "Reading attachments…",
            "Choose up to 5 attachments.", "Each attachment can be up to 10 MiB.", "Attachments can total up to 20 MiB.",
            "The filename is too long or contains invalid characters. Rename the file and select it again.",
            "Choose an image, PDF, TXT, LOG, MP4 or MOV file.", "Choose a non-empty attachment.",
            "Unable to read the attachment. Select it again.", "The attachment is invalid or damaged. Export it again and select the new file.",
            "Quit SparkleCopy and discard your unsent feedback?"
        ],
        "ja": [
            "発生した問題や改善のご提案をお聞かせください。", "連絡先メールアドレス", "有効なメールアドレスを入力してください。",
            "問題や提案", "何が起きましたか？再現できる場合は手順もお知らせください。", "有効な文字を 1～4,000 文字入力してください。",
            "環境情報を添付", "任意 · OS とアプリのバージョン、アーキテクチャ、システムの優先言語",
            "送信するのはメールアドレス、本文、選択した添付ファイルと環境情報です。クリップボードのライブラリはこの Mac に保存されます。",
            "フィードバックを送信", "送信中…", "再試行",
            "フィードバックを受信しました", "ご協力ありがとうございます。お問い合わせの際は下の番号をお伝えください。", "フィードバック番号",
            "受信を確認できませんでした。接続を確認して再試行してください。", "サービスが混み合っています。後で再試行してください。",
            "送信 ID が重複しました。もう一度送信してください。", "送信が拒否されました。入力内容を確認して再試行してください。",
            "現在フィードバックを送信できません。後で再試行してください。",
            "添付ファイル（任意）", "ファイルを追加", "添付ファイルを削除", "最大 5 個 · 各 10 MiB · 合計 20 MiB", "添付ファイルを読み込み中…",
            "添付ファイルは最大 5 個です。", "各添付ファイルは最大 10 MiB です。", "添付ファイルの合計は最大 20 MiB です。",
            "ファイル名が長すぎるか、無効な文字が含まれています。名前を変更して選択し直してください。",
            "画像、PDF、TXT、LOG、MP4、MOV を選択してください。", "空でないファイルを選択してください。",
            "添付ファイルを読み込めません。選択し直してください。", "ファイルが無効か破損しています。書き出し直して選択してください。",
            "未送信のフィードバックを破棄して SparkleCopy を終了しますか？"
        ],
        "de": [
            "Beschreibe ein Problem oder teile einen Vorschlag.", "Kontakt-E-Mail", "Gib eine gültige E-Mail-Adresse ein.",
            "Problem oder Vorschlag", "Was ist passiert? Gib nach Möglichkeit die Schritte zur Reproduktion an.", "Gib 1 bis 4.000 gültige Zeichen ein.",
            "Systeminformationen anhängen", "Optional · Betriebssystem- und App-Version, Architektur, bevorzugte Systemsprache",
            "Gesendet werden deine E-Mail-Adresse, Nachricht sowie ausgewählte Anhänge und Systeminformationen. Deine Zwischenablage bleibt auf diesem Mac.",
            "Feedback senden", "Wird gesendet …", "Erneut versuchen",
            "Feedback erhalten", "Danke für dein Feedback. Gib bei Rückfragen die Nummer unten an.", "Feedback-ID",
            "Noch keine Bestätigung. Prüfe deine Verbindung und versuche es erneut.", "Der Feedbackdienst ist ausgelastet. Versuche es später erneut.",
            "Die Sende-ID ist bereits vergeben. Sende dein Feedback erneut.", "Die Anfrage wurde abgelehnt. Prüfe deine Eingaben und versuche es erneut.",
            "Feedback ist vorübergehend nicht verfügbar. Versuche es später erneut.",
            "Anhänge (optional)", "Anhänge hinzufügen", "Anhang entfernen", "Bis zu 5 Dateien · je 10 MiB · insgesamt 20 MiB", "Anhänge werden gelesen …",
            "Wähle bis zu 5 Anhänge.", "Jeder Anhang darf bis zu 10 MiB groß sein.", "Alle Anhänge dürfen zusammen bis zu 20 MiB groß sein.",
            "Der Dateiname ist zu lang oder enthält ungültige Zeichen. Benenne die Datei um und wähle sie erneut.",
            "Wähle ein Bild, PDF, TXT, LOG, MP4 oder MOV.", "Wähle eine Datei mit Inhalt.",
            "Der Anhang kann nicht gelesen werden. Wähle ihn erneut.", "Der Anhang ist ungültig oder beschädigt. Exportiere ihn erneut und wähle die neue Datei.",
            "SparkleCopy beenden und das ungesendete Feedback verwerfen?"
        ],
        "fr": [
            "Décrivez un problème ou partagez une suggestion.", "Adresse e-mail de contact", "Saisissez une adresse e-mail valide.",
            "Problème ou suggestion", "Que s’est-il passé ? Indiquez si possible les étapes pour reproduire le problème.", "Saisissez de 1 à 4 000 caractères valides.",
            "Joindre les informations système", "Facultatif · versions du système et de l’app, architecture, langue système préférée",
            "L’envoi transmet votre e-mail, votre message, les pièces jointes et les informations système sélectionnées. La bibliothèque du presse-papiers reste sur ce Mac.",
            "Envoyer le commentaire", "Envoi en cours…", "Réessayer",
            "Commentaire reçu", "Merci pour votre commentaire. Indiquez le numéro ci-dessous lors d’un suivi.", "Numéro de suivi",
            "Aucune confirmation pour le moment. Vérifiez votre connexion et réessayez.", "Le service est occupé. Réessayez plus tard.",
            "L’identifiant d’envoi est déjà utilisé. Renvoyez votre commentaire.", "L’envoi a été refusé. Vérifiez les champs et réessayez.",
            "L’envoi de commentaires est momentanément indisponible. Réessayez plus tard.",
            "Pièces jointes (facultatif)", "Ajouter des fichiers", "Retirer la pièce jointe", "5 fichiers maximum · 10 MiB par fichier · 20 MiB au total", "Lecture des fichiers…",
            "Choisissez jusqu’à 5 pièces jointes.", "Chaque pièce jointe est limitée à 10 MiB.", "Le total des pièces jointes est limité à 20 MiB.",
            "Le nom du fichier est trop long ou contient des caractères invalides. Renommez-le puis sélectionnez-le à nouveau.",
            "Choisissez une image, un PDF, TXT, LOG, MP4 ou MOV.", "Choisissez un fichier non vide.",
            "Impossible de lire la pièce jointe. Sélectionnez-la à nouveau.", "La pièce jointe est invalide ou endommagée. Exportez-la à nouveau puis sélectionnez le nouveau fichier.",
            "Quitter SparkleCopy et supprimer votre avis non envoyé ?"
        ],
        "es": [
            "Describe un problema o comparte una sugerencia.", "Correo de contacto", "Introduce un correo de contacto válido.",
            "Problema o sugerencia", "¿Qué ocurrió? Si puedes, incluye los pasos para reproducirlo.", "Introduce entre 1 y 4000 caracteres válidos.",
            "Adjuntar datos del entorno", "Opcional · versiones del sistema y la app, arquitectura e idioma preferido del sistema",
            "Se enviarán tu correo, el mensaje, los archivos adjuntos y los datos del entorno que selecciones. La biblioteca del portapapeles se queda en este Mac.",
            "Enviar comentarios", "Enviando…", "Reintentar",
            "Comentarios recibidos", "Gracias por tus comentarios. Usa el número de abajo si necesitas hacer seguimiento.", "Número de seguimiento",
            "Aún no hay confirmación. Comprueba la conexión y vuelve a intentarlo.", "El servicio está ocupado. Vuelve a intentarlo más tarde.",
            "El identificador de envío ya está en uso. Vuelve a enviar tus comentarios.", "Se rechazó el envío. Revisa los campos y vuelve a intentarlo.",
            "El envío de comentarios no está disponible temporalmente. Inténtalo más tarde.",
            "Adjuntos (opcionales)", "Añadir archivos", "Eliminar adjunto", "Hasta 5 archivos · 10 MiB cada uno · 20 MiB en total", "Leyendo adjuntos…",
            "Elige hasta 5 archivos adjuntos.", "Cada adjunto puede ocupar hasta 10 MiB.", "Los adjuntos pueden sumar hasta 20 MiB.",
            "El nombre es demasiado largo o contiene caracteres no válidos. Cambia el nombre y vuelve a elegir el archivo.",
            "Elige una imagen, PDF, TXT, LOG, MP4 o MOV.", "Elige un archivo que no esté vacío.",
            "No se puede leer el adjunto. Vuelve a elegirlo.", "El adjunto no es válido o está dañado. Expórtalo de nuevo y elige el nuevo archivo.",
            "¿Salir de SparkleCopy y descartar los comentarios sin enviar?"
        ],
        "ko": [
            "겪은 문제나 개선 제안을 알려 주세요.", "연락 이메일", "유효한 이메일 주소를 입력해 주세요.",
            "문제 또는 제안", "어떤 일이 있었나요? 가능하면 문제를 재현하는 단계도 알려 주세요.", "유효한 문자 1~4,000자를 입력해 주세요.",
            "환경 정보 첨부", "선택 사항 · OS 및 앱 버전, 아키텍처, 시스템 기본 언어",
            "보내기를 누르면 이메일, 메시지, 선택한 첨부 파일과 환경 정보가 전송됩니다. 클립보드 보관함은 이 Mac에 저장됩니다.",
            "피드백 보내기", "보내는 중…", "다시 시도",
            "피드백이 접수되었습니다", "피드백에 감사드립니다. 추가 문의 시 아래 번호를 알려 주세요.", "피드백 번호",
            "아직 접수가 확인되지 않았습니다. 연결을 확인하고 다시 시도해 주세요.", "피드백 서비스가 혼잡합니다. 잠시 후 다시 시도해 주세요.",
            "전송 ID가 중복되었습니다. 피드백을 다시 보내 주세요.", "전송이 거부되었습니다. 입력 내용을 확인하고 다시 시도해 주세요.",
            "현재 피드백을 보낼 수 없습니다. 잠시 후 다시 시도해 주세요.",
            "첨부 파일(선택)", "파일 추가", "첨부 파일 제거", "최대 5개 · 파일당 10 MiB · 총 20 MiB", "첨부 파일 읽는 중…",
            "첨부 파일은 최대 5개까지 선택할 수 있습니다.", "첨부 파일 하나의 크기는 최대 10 MiB입니다.", "첨부 파일의 총 크기는 최대 20 MiB입니다.",
            "파일 이름이 너무 길거나 잘못된 문자가 있습니다. 이름을 바꾸고 다시 선택해 주세요.",
            "이미지, PDF, TXT, LOG, MP4 또는 MOV를 선택해 주세요.", "비어 있지 않은 파일을 선택해 주세요.",
            "첨부 파일을 읽을 수 없습니다. 다시 선택해 주세요.", "첨부 파일 형식이 잘못되었거나 손상되었습니다. 다시 내보낸 후 선택해 주세요.",
            "보내지 않은 피드백을 삭제하고 SparkleCopy를 종료할까요?"
        ],
        "pt-BR": [
            "Conte o que aconteceu ou compartilhe uma sugestão.", "E-mail de contato", "Insira um e-mail de contato válido.",
            "Problema ou sugestão", "O que aconteceu? Se possível, inclua os passos para reproduzir o problema.", "Insira de 1 a 4.000 caracteres válidos.",
            "Incluir informações do ambiente", "Opcional · versões do sistema e do app, arquitetura e idioma preferido do sistema",
            "O envio inclui seu e-mail, sua mensagem, os anexos e os dados de ambiente selecionados. A biblioteca da área de transferência fica neste Mac.",
            "Enviar feedback", "Enviando…", "Tentar novamente",
            "Feedback recebido", "Obrigado pelo feedback. Use o número abaixo se precisar acompanhar o caso.", "Número do feedback",
            "Ainda sem confirmação. Verifique a conexão e tente novamente.", "O serviço de feedback está ocupado. Tente novamente mais tarde.",
            "O identificador do envio já está em uso. Envie seu feedback novamente.", "O envio foi recusado. Revise os campos e tente novamente.",
            "O envio de feedback está temporariamente indisponível. Tente mais tarde.",
            "Anexos (opcional)", "Adicionar arquivos", "Remover anexo", "Até 5 arquivos · 10 MiB cada · 20 MiB no total", "Lendo anexos…",
            "Escolha até 5 anexos.", "Cada anexo pode ter até 10 MiB.", "Os anexos podem somar até 20 MiB.",
            "O nome do arquivo é longo demais ou contém caracteres inválidos. Renomeie o arquivo e selecione-o novamente.",
            "Escolha uma imagem, PDF, TXT, LOG, MP4 ou MOV.", "Escolha um arquivo que não esteja vazio.",
            "Não foi possível ler o anexo. Selecione-o novamente.", "O anexo é inválido ou está danificado. Exporte novamente e selecione o novo arquivo.",
            "Sair do SparkleCopy e descartar o feedback não enviado?"
        ],
        "it": [
            "Descrivi un problema o condividi un suggerimento.", "Email di contatto", "Inserisci un indirizzo email valido.",
            "Problema o suggerimento", "Cos’è successo? Se puoi, indica i passaggi per riprodurre il problema.", "Inserisci da 1 a 4.000 caratteri validi.",
            "Allega i dati di sistema", "Facoltativo · versioni di sistema e app, architettura e lingua di sistema preferita",
            "L’invio include la tua email, il messaggio, gli allegati e i dati di sistema selezionati. La raccolta degli appunti rimane su questo Mac.",
            "Invia feedback", "Invio in corso…", "Riprova",
            "Feedback ricevuto", "Grazie per il feedback. Usa il numero qui sotto per eventuali aggiornamenti.", "Numero del feedback",
            "Nessuna conferma ricevuta. Controlla la connessione e riprova.", "Il servizio è occupato. Riprova più tardi.",
            "L’identificativo di invio è già in uso. Invia di nuovo il feedback.", "L’invio è stato rifiutato. Controlla i campi e riprova.",
            "L’invio di feedback non è disponibile al momento. Riprova più tardi.",
            "Allegati (facoltativi)", "Aggiungi file", "Rimuovi allegato", "Fino a 5 file · 10 MiB ciascuno · 20 MiB totali", "Lettura degli allegati…",
            "Scegli fino a 5 allegati.", "Ogni allegato può occupare fino a 10 MiB.", "Gli allegati possono occupare fino a 20 MiB in totale.",
            "Il nome del file è troppo lungo o contiene caratteri non validi. Rinomina il file e selezionalo di nuovo.",
            "Scegli un’immagine, PDF, TXT, LOG, MP4 o MOV.", "Scegli un file non vuoto.",
            "Impossibile leggere l’allegato. Selezionalo di nuovo.", "L’allegato non è valido o è danneggiato. Esportalo di nuovo e scegli il nuovo file.",
            "Uscire da SparkleCopy e scartare il feedback non inviato?"
        ],
        "nl": [
            "Beschrijf een probleem of deel een suggestie.", "Contact-e-mailadres", "Vul een geldig e-mailadres in.",
            "Probleem of suggestie", "Wat is er gebeurd? Vermeld zo mogelijk de stappen om het probleem te herhalen.", "Voer 1 tot 4.000 geldige tekens in.",
            "Systeemgegevens meesturen", "Optioneel · systeem- en appversie, architectuur en voorkeurstaal van het systeem",
            "Je e-mailadres, bericht, gekozen bijlagen en systeemgegevens worden verzonden. Je klembordbibliotheek blijft op deze Mac.",
            "Feedback verzenden", "Verzenden…", "Opnieuw proberen",
            "Feedback ontvangen", "Bedankt voor je feedback. Gebruik het onderstaande nummer bij vervolgvragen.", "Feedbacknummer",
            "Nog geen bevestiging. Controleer je verbinding en probeer het opnieuw.", "De feedbackservice is bezet. Probeer het later opnieuw.",
            "De verzend-ID is al in gebruik. Verzend je feedback opnieuw.", "Het bericht is geweigerd. Controleer de velden en probeer het opnieuw.",
            "Feedback is tijdelijk niet beschikbaar. Probeer het later opnieuw.",
            "Bijlagen (optioneel)", "Bestanden toevoegen", "Bijlage verwijderen", "Maximaal 5 bestanden · elk 10 MiB · samen 20 MiB", "Bijlagen lezen…",
            "Kies maximaal 5 bijlagen.", "Elke bijlage mag maximaal 10 MiB zijn.", "Alle bijlagen samen mogen maximaal 20 MiB zijn.",
            "De bestandsnaam is te lang of bevat ongeldige tekens. Hernoem het bestand en kies het opnieuw.",
            "Kies een afbeelding, PDF, TXT, LOG, MP4 of MOV.", "Kies een bestand dat niet leeg is.",
            "De bijlage kan niet worden gelezen. Kies het bestand opnieuw.", "De bijlage is ongeldig of beschadigd. Exporteer het opnieuw en kies het nieuwe bestand.",
            "SparkleCopy afsluiten en je niet-verzonden feedback verwijderen?"
        ],
        "ru": [
            "Расскажите о проблеме или поделитесь предложением.", "Электронная почта для связи", "Введите действительный адрес электронной почты.",
            "Проблема или предложение", "Что произошло? По возможности опишите шаги для воспроизведения.", "Введите от 1 до 4 000 допустимых символов.",
            "Приложить сведения о системе", "Необязательно · версии ОС и приложения, архитектура и предпочитаемый язык системы",
            "При отправке передаются адрес почты, сообщение, выбранные вложения и сведения о системе. История буфера обмена остаётся на этом Mac.",
            "Отправить отзыв", "Отправка…", "Повторить",
            "Отзыв получен", "Спасибо за отзыв. Укажите номер ниже, если захотите уточнить детали.", "Номер отзыва",
            "Подтверждение ещё не получено. Проверьте подключение и повторите попытку.", "Сервис перегружен. Попробуйте позже.",
            "Идентификатор отправки уже используется. Отправьте отзыв ещё раз.", "Отправка отклонена. Проверьте поля и повторите попытку.",
            "Отправка отзывов временно недоступна. Попробуйте позже.",
            "Вложения (необязательно)", "Добавить файлы", "Удалить вложение", "До 5 файлов · по 10 MiB · всего 20 MiB", "Чтение вложений…",
            "Выберите не более 5 вложений.", "Размер каждого вложения не должен превышать 10 MiB.", "Общий размер вложений не должен превышать 20 MiB.",
            "Имя файла слишком длинное или содержит недопустимые символы. Переименуйте файл и выберите его заново.",
            "Выберите изображение, PDF, TXT, LOG, MP4 или MOV.", "Выберите непустой файл.",
            "Не удалось прочитать вложение. Выберите файл заново.", "Вложение недопустимо или повреждено. Экспортируйте его заново и выберите новый файл.",
            "Выйти из SparkleCopy и удалить неотправленный отзыв?"
        ]
    ]
}
