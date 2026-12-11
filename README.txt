COMP — автоматическая установка Windows 11 Pro (версия 5)
==========================================================

ЧТО ПРОИСХОДИТ
1. Установка Windows полностью автоматическая: украинский язык, раскладки UA + EN,
   часовой пояс Киев, Windows 11 Pro, диск 0 размечается заново.
2. Компьютер получает случайное имя COMP-10000..COMP-99999 (ещё до первого входа).
3. Создаётся администратор LocalAdmin БЕЗ ПАРОЛЯ (пароль никогда не истекает),
   вход выполняется автоматически, в том числе после перезагрузок.
4. После входа само открывается окно «COMP setup» и по очереди:
   а) ставит драйверы из Windows Update — по одному, с названием и размером каждого;
      драйвер, который не поставился за 20 минут, пропускается и записывается в лог;
   б) ставит Microsoft Office официальным установщиком Microsoft
      (Office Deployment Tool) — БЕЗ лицензии и активации;
   в) ставит WhatsApp, Slack и AnyDesk;
   г) выполняет кастомную команду из CustomCommand.ps1 (PowerShell).
   Окно не закрывать. Если нужна перезагрузка, установка продолжится сама
   после автоматического входа. Когда всё готово, задача удаляет себя.
   На рабочем столе установщик ничего не создаёт.

ФАЙЛЫ
  autounattend.xml                                    — ответы для установщика Windows
  sources\$OEM$\$$\Setup\Scripts\SetComputerName.ps1  — случайное имя ПК
  sources\$OEM$\$$\Setup\Scripts\SetupComplete.cmd    — копирует скрипты и создаёт задачу
  sources\$OEM$\$$\Setup\Scripts\PostInstall.ps1      — драйверы, Office, приложения
  sources\$OEM$\$$\Setup\Scripts\CustomCommand.ps1    — ВАША КАСТОМНАЯ КОМАНДА (PowerShell)

КАСТОМНАЯ КОМАНДА
  На флешке:            USB:\sources\$OEM$\$$\Setup\Scripts\CustomCommand.ps1
  На установленном ПК:  C:\ProgramData\COMP-Setup\CustomCommand.ps1
  Сейчас там заглушка:  ping 1.1.1.1
  Пишется на PowerShell. Выполняется один раз, в самом конце (даже если что-то до
  этого не установилось), с правами администратора. Вывод и код возврата пишутся
  в PostInstall.log. Команда не должна ничего спрашивать (Read-Host, pause).

НАСТРОЙКИ (блок SETTINGS в начале PostInstall.ps1)
  $MaxDriverPasses      = 1    раунды драйверов: 0 = пропустить драйверы, 1 = обычно хватает
  $DriverTimeoutMinutes = 20   лимит на один драйвер
  $Apps                        список приложений (WhatsApp, Slack, AnyDesk)
  $OfficeProductId / $OfficeChannel   какой Office ставить:
    O365ProPlusRetail       / Current          — Microsoft 365 Apps for enterprise (по умолчанию)
    O365BusinessRetail      / Current          — Microsoft 365 Apps for business
    HomeBusiness2024Retail  / Current          — Office Home & Business 2024
    ProPlus2024Volume       / PerpetualVL2024  — Office LTSC Professional Plus 2024
  $KeepAutoLogon = $true       постоянный автовход ($false — только на время установки)

РУЧНОЙ ЗАПУСК (PowerShell от имени администратора)
  Продолжить или повторить установку (уже установленное пропускается):
    powershell -ExecutionPolicy Bypass -File C:\ProgramData\COMP-Setup\PostInstall.ps1 -Manual
  Только кастомная команда:
    powershell -ExecutionPolicy Bypass -File C:\ProgramData\COMP-Setup\PostInstall.ps1 -CustomOnly

КАК СКОПИРОВАТЬ НА ФЛЕШКУ
  1. autounattend.xml — в корень флешки (рядом с папкой sources), с заменой.
  2. Папку sources из архива объедините с папкой sources на флешке, с заменой файлов
     (оригинальные файлы Windows не удалять).
  3. Старый CustomCommand.cmd в sources\$OEM$\$$\Setup\Scripts можно удалить.
  4. Подключите Ethernet. Сначала проверьте на пустом тестовом ПК.

ЛОГИ
  C:\ProgramData\COMP-Setup\Setup.log        — имя ПК, учётная запись, создание задачи
  C:\ProgramData\COMP-Setup\PostInstall.log  — драйверы, Office, приложения, команда
  В конце лога перечислены пропущенные драйверы — их можно поставить вручную:
  Параметры > Центр обновления Windows > Дополнительные параметры > Необязательные обновления.

ВАЖНО
  - Диск 0 СТИРАЕТСЯ ПОЛНОСТЬЮ без вопросов. Не подключать флешку к ПК с нужными данными.
  - Учётная запись без пароля + автовход: любой, у кого есть физический доступ к ПК,
    попадает в систему с правами администратора. Пока установка не завершена, скрипт
    снова делает пароль пустым, если его кто-то задал.
  - Ключ VK7JG-NPHTM-C97JM-9MPGT-3V66T в autounattend.xml — публичный ключ установки
    Microsoft. Он только выбирает редакцию Pro и НЕ активирует Windows.
  - Образ Windows на флешке должен содержать украинский язык и редакцию «Windows 11 Pro»
    и быть для обычных процессоров (x64), не для ARM/Snapdragon.
  - Если интернета нет 30 минут, установка ждёт следующей перезагрузки/входа.
