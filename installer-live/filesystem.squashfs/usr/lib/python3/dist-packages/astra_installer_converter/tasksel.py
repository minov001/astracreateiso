from typing import List

from astra_installer_converter.directive import Directive, ConversionType


def choose_task(tasks_list: List[str], vocabulary: dict) -> List[str]:
    converted_values = []
    tasks = list(filter(None, [task.strip() for task in tasks_list]))

    for task in tasks:
        for key, values in vocabulary.items():
            if task in values:
                converted_values.append(key)
                break
    return converted_values


def first(value: str, line: str, lineno: int) -> Directive:
    tasks_list = value.split(',')

    vocabulary = {
        'Fly': ['Fly desktop', 'Fly', 'Графический интерфейс Fly'],
        'Office': ['Office suite', 'Office', 'Офисные приложения'],
        'Graphics': ['Graphic tools', 'Graphics', 'Средства работы с графикой'],
        'Multimedia': ['Multimedia', 'Средства мультимедиа'],
        'Base': ['Base packages', 'Base', 'Консольные утилиты'],
        'Ufw': ['Ufw firewall', 'Ufw', 'Средства фильтрации сетевых пакетов ufw'],
        'Fly-ssh': ['SSH server', 'Fly-ssh', 'Средства удаленного подключения SSH'],
        'Remoteconn-xrdp': ['Xrdp — remote access server', 'Remoteconn-xrdp', 'Xrdp — сервер удаленного доступа'],
        'Remoteconn-X11vnc': ['X11vnc — remote access server', 'Remoteconn-X11vnc', 'X11vnc — сервер удаленного доступа'],
        'firefox-browser': ['Firefox Browser', 'firefox-browser', 'Браузер Firefox'],
        'chrome-gost-browser': ['Chromium-gost Browser', 'chrome-gost-browser', 'Браузер Chromium-gost'],
        'ya-browser': ['Yandex Browser', 'ya-browser', 'Браузер Яндекс'],
        'myoffice': ['MyOffice — document editor', 'myoffice', 'МойОфис — редактор документов'],
        'Zenmapinst': ['Zenmap — GUI network scanning', 'Zenmapinst', 'Zenmap — GUI сканирование сети'],
        'Remminainst': ['Remmina — client network connection', 'Remminainst', 'Remmina — клиент удалённого подключения'],
        'flameshots': ['Flameshot — screenshot software', 'flameshots', 'Flameshot — многофункциональный снимок экрана'],
        'Doublecmdinst': ['Double Commander — file manager', 'Doublecmdinst', 'Double Commander — файловый менеджер'],
        'Drawioinst': ['Draw.io — diagram and chart creation', 'Drawioinst', 'Draw.io — создание диаграмм и схем'],
        'hardinfoinst': ['Hardinfo2 — system info', 'hardinfoinst', 'Hardinfo2 — информация о системе'],
        'gitgui': ['Git GUI', 'gitgui', 'Git GUI — графический интерфейс для git'],
        # Hardened
        # Database
    }

    converted_values = choose_task(tasks_list, vocabulary)
    converted_values.append('hidden')

    return Directive({'tasks': converted_values}, line, ConversionType.OneToOne, lineno)


def include(value: str, line: str, lineno: int) -> Directive:
    import csv
    dialect = csv.Sniffer().sniff(value)
    delimiter = str(dialect.delimiter)
    if delimiter == ' ':
        return Directive({'packages': value}, line, ConversionType.OneToOne, lineno)
    packages = [val.strip() for val in value.split(delimiter) if val]
    return Directive({'packages': " ".join(packages)}, line, ConversionType.OneToOne, lineno)


tasksel_map = {
    'first': first,
    'include': include,
}
