import copy

from astra_installer_converter.directive import Directive, ConversionType, fragment
from astra_installer_converter.keyboard import keyboard_map
from astra_installer_converter.mirror import mirror_map, apt_map, ntp_map
from astra_installer_converter.netcfg import netcfg_map
from astra_installer_converter.partman import (
    partman_map,
    partman_default_fs,
    partman_erase,
    partman_vg,
    efi,
    fs_label,
    passphrase,
    partman_raid_recipe,
)
from astra_installer_converter.tasksel import tasksel_map, choose_task
from astra_installer_converter.translator import _
from astra_installer_converter.user import user_map


class AcceptLicense:
    def __init__(self) -> None:
        self.__accepted = False

    @property
    def accepted(self) -> bool:
        return self.__accepted

    def accept_license(self, value: str, line: str, lineno: int) -> Directive:
        self.__accepted = value == 'true'
        return Directive({'license': self.accepted}, line, ConversionType.OneToOne, lineno)


astra_license = AcceptLicense()


def debconf_fragment(value: str, line: str, lineno: int) -> fragment:
    chunks = line.split(' ')
    try:
        key = f'{chunks[0]} {chunks[1]}'
    except IndexError:
        key = _('error at fragment: {chunks}').format(chunks=chunks)
    return fragment({'debconf-selections': {key: line}}, line, lineno)


def late_command(value: str, line: str, lineno: int) -> Directive:
    splitted = value.split(';')
    in_target = list(filter(lambda x: x != '' and 'in-target' in x, splitted))
    not_in_target = list(filter(lambda x: x != '' and 'in-target' not in x, splitted))
    directive = {}
    if in_target:
        prepared = [x.strip()[len('in-target') + 1 :] for x in in_target]
        directive = {'late_command_in_target': ';\n'.join(prepared)}
    if not_in_target:
        prepared = [x.strip() for x in not_in_target]
        directive['late_command'] = ';\n'.join(prepared)
    return Directive(
        directive, line, ConversionType.OneToOne if in_target or not_in_target else ConversionType.PassThru, lineno
    )


def early_command(value: str, line: str, lineno: int) -> Directive:
    directive = {'early_command': value}
    return Directive(directive, line, ConversionType.OneToOne, lineno)


def os_check(value: str, line: str, lineno: int) -> Directive:
    res = {'mode': None}
    if 'Maximum' in value:
        insert_at_none(res, 2)
    elif 'Advanced' in value:
        insert_at_none(res, 1)
    elif 'Base' in value:
        insert_at_none(res, 0)
    return Directive(res, line, ConversionType.OneToOne, lineno)


def additional_settings(value: str, line: str, lineno: int) -> Directive:
    additions = value.split(',')
    vocabulary = {
        'custom-enable-composit': ['custom-enable-composit', 'Enable composit manager', 'Включить композит менеджер'],
        'custom-install-bitrix': ['custom-install-bitrix', 'Install bitrix', 'Установить bitrix'],
        'custom-install-spravki-bk': ['custom-install-spravki-bk', 'Install Spravki bk', 'Установить Справки БК'],
        'custom-install-spo-anketa': ['custom-install-spo-anketa', 'Install SPO Anketa', 'Установить СПО Анкета ГС (МС)'],
        'custom-enable-fstrim': ['custom-enable-fstrim', 'Enable fstrim', 'Включить fstrim'],
        'custom-install-mount-smb': ['custom-install-mount-smb', 'Mount smb share', 'Смонтировать общие каталоги через smb'],
        'custom-install-mount-pam': ['custom-install-mount-pam', 'Mount pam share', 'Смонтировать общие каталоги через pam'],
        'custom-install-mount-autofs': ['custom-install-mount-autofs', 'Mount autofs share', 'Смонтировать общие каталоги через autofs'],
        'custom-install-cryptopro': ['custom-install-cryptopro', 'Install CryptoPro CSP', 'Установить CryptoPro CSP'],
        'custom-install-gosplugin': ['custom-install-gosplugin', 'Install gosplugin', 'Установить Госплагин'],
        'custom-install-r7office': ['custom-install-r7office', 'Install R7 office', 'Установить R7 office'],
        'custom-install-assistant': ['custom-install-assistant', 'Install Assistant', 'Установить Ассистент'],
        'custom-install-grandsmeta': ['custom-install-grandsmeta', 'Install grandsmeta', 'Установить ГРАНД-Смета'],
        'custom-install-virtualbox': ['custom-install-virtualbox', 'Install VirtualBox', 'Установить VirtualBox'],
        'custom-repo-frozen-astra': ['custom-repo-frozen-astra', 'Add frozen repository Astra', 'Добавить frozen репозиторий Astra'],
        'custom-repo-local': ['custom-repo-local', 'Add local repository', 'Добавить локальный репозиторий'],
        'custom-repo-local-astra': ['custom-repo-local-astra', 'Add local repository Astra', 'Добавить локальный репозиторий Astra'],
        'custom-update-chromiumgost': ['custom-update-chromiumgost', 'Update chromium-gost from repository github', 'Установка chromium-gost из репозитория github'],
        'astra-mic-control': [
            'astra-mic-control',
            'Enable Mandatory Integrity Control',
            'Мандатный контроль целостности',
        ],
        'astra-mac-control': ['astra-mac-control', 'Enable Mandatory Access Control', 'Мандатное управление доступом'],
        'astra-digsig-control': ['astra-digsig-control', 'Enable ELF signature check', 'Замкнутая программная среда'],
        'astra-secdel-swapwiper': [
            'astra-secdel-swapwiper',
            'Clearing freed external memory',
            'Очистка освобождаемой внешней памяти',
        ],
        'astra-nobootmenu-control': [
            'astra-nobootmenu-control',
            'Disable bootloader menu show up',
            'Запрет вывода меню загрузчика',
        ],
        'astra-ptrace-lock': ['astra-ptrace-lock', 'Disable ptrace capability', 'Запрет трассировки ptrace'],
        'astra-sudo-control': [
            'astra-sudo-control',
            'Request password for sudo command',
            'Запрос пароля для команды sudo',
        ],
        'astra-nochmodx-lock': [
            'astra-nochmodx-lock',
            'Disable non-execution bit setup',
            'Запрет установки бита исполнения',
        ],
        'astra-interpreters-lock': [
            'astra-interpreters-lock',
            'Enable scripts lock',
            'Запрет исполнения скриптов пользователя',
        ],
        'astra-macros-lock': ['astra-macros-lock', 'Enable macros lock', 'Запрет исполнения макросов пользователя'],
        'astra-console-lock': ['astra-console-lock', 'Enable console lock', 'Запрет консоли'],
        'astra-ulimits-control': ['astra-ulimits-control', 'Enable system limits', 'Системные ограничения ulimits'],
        'astra-noautonet-control': [
            'astra-noautonet-control',
            'Disable automatic network configuration',
            'Запрет автонастройки сети',
        ],
        'astra-installer-localtime-control': [
            'astra-installer-localtime-control',
            'Local time for system clock',
            'Местное время для системных часов',
        ],
        'custom-install-kvm': ['custom-install-kvm', 'Install KVM', 'Установить KVM'],
        'custom-install-kvm-guest': ['custom-install-kvm-guest', 'Install kvm guest components', 'Установить гостевые компоненты KVM'],
        'custom-change-remote-con-settings': ['custom-change-remote-con-settings', 'Changing remote connection settings', 'Настройка удаленных подключений'],
        'custom-install-ad-sssd': ['custom-install-ad-sssd', 'Install fly-admin-ad-sssd', 'Установить fly-admin-ad-sssd'],
        'custom-exec-latest-cmd': ['custom-exec-latest-cmd', 'Run script end of the installation', 'Выполнить скрипт в конце установки'],
        'custom-transfer-system-to-btrfs-subvolume': ['custom-transfer-system-to-btrfs-subvolume', 'Transfer system to btrfs subvolume', 'Перенос системы на btrfs subvolume'],
    }

    converted_values = choose_task(additions, vocabulary)
    output = {} if not converted_values else {'features': converted_values}
    return Directive(output, line, ConversionType.OneToOne, lineno)


# Translation table to map from preseed values to autoinstall ones.
# key: d-i style directive key
# value: dictionary for simple mapping, function for more exciting one
preseed_map = {
    # 'localechooser/languagelist': {'installer_locale': {'all': ['ru_RU', 'en_US'], 'default': None}}, it is a part
    # of installer configuration
    'debian-installer/locale': {'locales': []},
    'time/zone': {'timezone': None},
    'partman/default_filesystem': partman_default_fs,
    'partman-auto': partman_map,
    'partman-auto-raid/recipe': partman_raid_recipe,
    'partman-auto-lvm/new_vg_name': partman_vg,
    'partman-crypto/passphrase': passphrase,
    'partman-auto-crypto/erase_disks': partman_erase,
    'partman-efi/non_efi_system': efi,
    'partman-partitioning/choose_label': fs_label,
    'astra-additional-setup/os-check': os_check,
    'astra-additional-setup/additional-settings-smolensk': additional_settings,
    'astra-additional-setup/additional-settings-orel': additional_settings,
    'astra-additional-setup/additional-settings-voronezh': additional_settings,
    'astra-license/license': astra_license.accept_license,
    'preseed/late_command': late_command,
    'tasksel': tasksel_map,
    'pkgsel': tasksel_map,
    'keyboard-configuration': keyboard_map,
    'netcfg': netcfg_map,
    'mirror': mirror_map,
    'clock-setup': ntp_map,
    'apt-setup': apt_map,
    'passwd': user_map,
    'grub-installer': user_map,
    'base-installer': user_map,
    'preseed/early_command': early_command,
}


def dispatch(line: str, pkg: str, key: str, value: str, linenumber: int) -> fragment:
    key_part = key.split('/')
    try:
        mapped_map = preseed_map.get(key_part[0], {})
        mapped = mapped_map.get('/'.join(key_part[1:]) if len(key_part) > 2 else key_part[1], '')
    except IndexError:
        return Directive({}, line, ConversionType.Unsupported, linenumber)

    if mapped or key in preseed_map:
        # do we know how to convert this item?
        mapped_key = mapped or preseed_map[key]
        if callable(mapped_key):
            return mapped_key(value, line, linenumber)
        output = insert_at_none(copy.deepcopy(mapped_key), value)
        convert_type = ConversionType.OneToOne
        return Directive(output, line, convert_type, linenumber)
    else:
        # is this an installer item we don't support?
        if pkg == 'd-i' or not line.startswith('d-i'):
            return Directive({}, line, ConversionType.Unsupported, linenumber)

        return debconf_fragment(value, line, linenumber)


def convert(line: str, linenumber=None) -> fragment:
    """Convert Debian install preseed line to Subiquity directive equivalent.

    Returns
    -------
    directive
        Directive object

    """
    # assumptions:
    #  can process one line at a time
    #  whitespace-only lines and comments should pass thru

    trimmed = line.strip()
    tokens = list(filter(None, trimmed.split(' ')))

    try:
        pkg = tokens[0]
    except IndexError:
        pkg = None

    if not pkg or pkg.startswith('#'):
        return Directive({}, line, ConversionType.PassThru, linenumber)

    value = ''
    if len(tokens) > 3:
        value = ' '.join(tokens[3:])
        if value.startswith('"'):
            value = value.strip('"')
        elif value.endswith('"'):
            # if value was example (echo "123") then become (echo "123)
            # fix: append " to end if count is odd
            value = value.strip('"')
            value += '"'

    key = ''
    if len(tokens) > 1:
        key = tokens[1]

    return dispatch(line, pkg, key, value, linenumber)


def insert_at_none(tree: dict, value) -> dict:
    """Walk tree looking for None or empty array, then insert value."""
    for key in tree:
        cur = tree[key]
        if isinstance(cur, dict):
            tree[key] = insert_at_none(cur, value)
        elif isinstance(cur, list) and len(cur) == 0:
            tree[key] = value.split(',')
        elif cur is None:
            tree[key] = value
    return tree
