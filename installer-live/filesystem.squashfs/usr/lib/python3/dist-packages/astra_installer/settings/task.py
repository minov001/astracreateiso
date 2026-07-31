import subprocess
from typing import List, Set, Optional

from astra_installer.settings.component import Component, ComponentId, ComponentType


class Task(Component):
    name_by_id = {
        'Base': 'Console utilities',
        'DesktopSystemTools': 'Desktop system tools',
        'ServerSystemTools': 'Server system tools',
        'Fly': 'Fly GUI',
        'Office': 'Office applications',
        'Graphics': 'Graphics tools',
        'Multimedia': 'Multimedia',
        'Fly-qml': 'Touchscreen support',
        'Development': 'Development tools',
        'Fly-ssh': 'SSH server',
        'Database': 'Databases',
        'Fly-web': 'Secure WEB server',
        'hidden': 'Hidden task',
        'FlyDrivers': 'Tuning video drivers',
        'Ufw': 'Network packets filtering tools ufw',
        'Hardened': 'Hardened kernel',
        'Remoteconn-xrdp': 'Xrdp — remote access server',
        'Remoteconn-X11vnc': 'X11vnc — remote access server',
        'firefox-browser': 'Firefox Browser',
        'chrome-gost-browser': 'Chromium-gost Browser',
        'ya-browser': 'Yandex Browser',
        'myoffice': 'MyOffice — document editor',
        'Zenmapinst': 'Zenmap — GUI network scanning',
        'Remminainst': 'Remmina — client network connection',
        'flameshots': 'Flameshot — screenshot software',
        'Doublecmdinst': 'Double Commander — file manager',
        'Drawioinst': 'Draw.io — diagram and chart creation',
        'hardinfoinst': 'Hardinfo2 — system info',
        'gitgui': 'Git GUI',
    }

    def __init__(
        self,
        ident: ComponentId,
        name: str,
        desc: str,
        enabled: bool,
        selected: bool,
        visible: bool,
        priority: float,
        hook_path: str,
        dependencies: List[ComponentId],
        enhances: Set[ComponentId],
        packages: Optional[set] = None,
    ) -> None:
        super().__init__(ident, name, desc, desc, enabled, selected, visible, priority, dependencies)
        self.hook_path = hook_path
        self.enhances = enhances
        self.__task_packages = packages or set()
        self.ctype = ComponentType.tasksel

    @property
    def tasksel_name(self) -> str:
        return self.ident

    @property
    def packages(self) -> set:
        return self.__task_packages

    def is_installed(self, installedpkgs: Set[str]) -> bool:
        # Python impl does not give performance improvement for some reason
        # blacklist = {'baytrail-install', 'fly-all-main'}
        # result = subprocess.run('tasksel --task-packages {task}'.format(task=self.ident),
        #                         shell=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        # if result.returncode == 0:
        #     for line in result.stdout.split():
        #         if line.decode() not in installedpkgs:
        #             return False
        #     # return set(result.stdout.split()).issubset(installedpkgs)
        #     return True
        # else:
        #     return False
        # return is_task_installed(self.ident)
        if len(self.__task_packages) == 0:
            return False
        installed_task_packages = self.__task_packages.intersection(installedpkgs)
        percentage = (
            float(len(installed_task_packages)) / float(len(self.__task_packages)) * 100
            if self.__task_packages
            else 100
        )
        return percentage > 70

    @staticmethod
    def get_name_by_id(ident: str) -> str:
        return Task.name_by_id.get(ident, ident)

    def get_task_packages(self) -> None:
        result = subprocess.run(
            f'tasksel --task-packages {self.ident}',
            shell=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        self.__task_packages = (
            {bytestring.decode() for bytestring in result.stdout.split()} if result.returncode == 0 else set()
        )
