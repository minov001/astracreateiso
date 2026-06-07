import math
import traceback
from dataclasses import dataclass
from enum import Enum
from typing import List, TYPE_CHECKING, Dict

from astra_installer.logs.logger import Logger
from astra_installer.settings.progress_manager import ProgressManager, InstallationStatus
from astra_installer.setup.common.product_package import ProductPackageInstall
from astra_installer.translator import _

if TYPE_CHECKING:
    from astra_installer.setup.common.additional_packages import AdditionalPackagesInstall
    from astra_installer.setup.common.additional_users_setup import AdditionalUsersSetup
    from astra_installer.setup.common.disk import DiskInstall
    from astra_installer.setup.common.grub import GrubInstall
    from astra_installer.setup.common.hostname import HostnameInstall
    from astra_installer.setup.common.kscreen_manager import KScreenManagerInstall
    from astra_installer.setup.common.layout import LayoutInstall
    from astra_installer.setup.common.network_manager import NetworkManagerInstall
    from astra_installer.setup.common.nfs import NfsInstall
    from astra_installer.setup.common.ntp import NtpInstall
    from astra_installer.setup.common.oem_install import OEMInstall
    from astra_installer.setup.common.security import SecurityInstall
    from astra_installer.setup.common.system_locale import LocaleInstall
    from astra_installer.setup.common.tasks import TasksInstall
    from astra_installer.setup.common.timezone import TimezoneInstall
    from astra_installer.setup.common.user_setup import UserSetup


class StepStatus(Enum):
    PENDING = "pending"
    RUNNING = "running"
    COMPLETED = "completed"
    SKIPPED = "skipped"
    FAILED = "failed"


@dataclass(frozen=True)
class ProgressRange:
    start: float
    end: float


class ProgressStep:
    def __init__(self, name: str, description: str, action: callable, weight: float = 1.0, hold: bool = False):
        self.name = name
        self.description = description
        self.weight = weight
        self._enabled = True
        self.status = StepStatus.PENDING
        self._action = action
        self._unskippable = hold

    @property
    def enabled(self) -> bool:
        return self._enabled

    def enable(self) -> None:
        self._enabled = True

    @property
    def unskippable(self):
        return self._unskippable

    def disable(self) -> None:
        if self._unskippable:
            return
        self._enabled = False
        self.status = StepStatus.SKIPPED

    def execute(self) -> None:
        self.status = StepStatus.RUNNING
        self._action()
        self.status = StepStatus.COMPLETED

    def __str__(self) -> str:
        return f"{self.name} with status: {self.status.value}"


class ProgressCalculator:
    def __init__(self, active_steps: List[ProgressStep]):
        self._active_steps = active_steps
        self._progress_ranges: Dict[str, ProgressRange] = {}
        self._calculate_progress_ranges()

    def _calculate_progress_ranges(self) -> None:
        if not self._active_steps:
            return

        total_weight = sum(step.weight for step in self._active_steps)

        # Нормализация весов к 100%
        target_total = 100
        normalization_factor = target_total / total_weight

        # Первый проход: вычисление базовых целых значений и остатков
        step_progress_data = []
        total_allocated = 0

        for step in self._active_steps:
            raw_progress = step.weight * normalization_factor
            base_progress = int(raw_progress)
            remainder = raw_progress - base_progress
            step_progress_data.append((step, base_progress, remainder))
            total_allocated += base_progress

        # Распределение остатка по шагам с наибольшими дробными частями
        remaining = target_total - total_allocated
        if remaining > 0:
            # Сортируем по убыванию остатка для справедливого распределения
            step_progress_data.sort(key=lambda x: x[2], reverse=True)

            # Распределяем остаток
            for i in range(remaining):
                step, base, rem = step_progress_data[i]
                step_progress_data[i] = (step, base + 1, rem)

        # Восстановление исходного порядка этапов
        step_progress_data.sort(key=lambda x: self._active_steps.index(x[0]))

        # Построение непрерывных диапазонов прогресса
        current_progress = 0
        for i, (step, progress, _) in enumerate(step_progress_data):
            end_progress = current_progress + progress

            # Для последнего шага гарантируем достижение 100%
            if i == len(step_progress_data) - 1:
                end_progress = target_total

            self._progress_ranges[step.name] = ProgressRange(
                start=current_progress,
                end=end_progress
            )
            current_progress = end_progress

    def get_progress_range(self, step: ProgressStep) -> ProgressRange:
        return self._progress_ranges[step.name]


class InstallationBuilder:
    def __init__(self):
        self._steps: List[ProgressStep] = []
        self._skipped_steps: List[str] = []

    def add_step(self, step: ProgressStep) -> 'InstallationBuilder':
        self._steps.append(step)
        return self

    def skip_step(self, step_name: str) -> 'InstallationBuilder':
        self._skipped_steps.append(step_name)
        return self

    def skip_steps(self, step_names: List[str]) -> 'InstallationBuilder':
        self._skipped_steps.extend(step_names)
        return self

    def build(self) -> 'InstallationExecutor':
        Logger.log(f'Steps for skip {self._skipped_steps}')
        for step in self._steps:
            if step.name in self._skipped_steps:
                step.disable()

        active_steps = [step for step in self._steps if step.enabled]
        Logger.log(f'Active steps {[step.name for step in active_steps if not step.unskippable]}')

        if not active_steps:
            dummy_step = [StepFactory.dummy_step()]
            return InstallationExecutor(dummy_step, ProgressCalculator(dummy_step))

        progress_calc = ProgressCalculator(active_steps)
        return InstallationExecutor(active_steps, progress_calc)


class InstallationExecutor:

    def __init__(
            self,
            active_steps: List[ProgressStep],
            progress_calc: ProgressCalculator,
    ):
        self._active_steps = active_steps
        self._progress_calc = progress_calc
        self._status = InstallationStatus()
        self._current_step_index = 0

    def execute(self) -> bool:
        try:
            for step in self._active_steps:
                Logger.log(f'Start {step}')
                self._execute_single_step(step)
                Logger.log(f'Finished {step}')

            ProgressManager.finished(self._status.success())
            return True

        except:
            Logger.log(traceback.format_exc())
            ProgressManager.finished(self._status.fail())
            return False

    def _execute_single_step(self, step: ProgressStep) -> None:
        progress_range = self._progress_calc.get_progress_range(step)

        ProgressManager.change_progress(
            math.floor(progress_range.start),
            math.floor(progress_range.end),
            step.description
        )

        step.execute()


class StepFactory:
    @staticmethod
    def dummy_step() -> ProgressStep:
        def action():
            pass

        return ProgressStep(
            name="dummy_step",
            description="",
            action=action,
            weight=1
        )

    @staticmethod
    def time_sync(ntp: 'NtpInstall') -> ProgressStep:
        return ProgressStep(
            name="time_sync",
            description="",
            action=ntp.sync_time,
            weight=1
        )

    @staticmethod
    def kscreen_save(kscreen_manager: 'KScreenManagerInstall') -> ProgressStep:
        return ProgressStep(
            name="kscreen",
            description="",
            action=kscreen_manager.save,
            weight=1
        )

    @staticmethod
    def early_command(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="early_command",
            description=_("Run user commands before install"),
            action=disk.run_early_command,
            weight=1.0
        )

    @staticmethod
    def partition(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="partition",
            description=_("Disk partitioning"),
            action=disk.create_partitions,
            weight=1.0
        )

    @staticmethod
    def mount(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="mount",
            description=_("Disk partitioning"),
            action=disk.mount_partitions,
            weight=1.0
        )

    @staticmethod
    def debootstrap(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="debootstrap",
            description=_("Preparing for installation"),
            action=disk.debootstrap,
            weight=28.0
        )

    @staticmethod
    def chroot(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="chroot",
            description=_("Preparing the environment"),
            action=disk.make_chroot,
            weight=1.0
        )

    @staticmethod
    def install_default_answers(tasks: 'TasksInstall') -> ProgressStep:
        return ProgressStep(
            name="dpkg",
            description=_("Preparing the environment"),
            action=tasks.install_default_answers,
            weight=1.0
        )

    @staticmethod
    def write_configs(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="configs",
            description=_('Recording a markup template'),
            action=disk.write_configs,
            weight=1.0
        )

    @staticmethod
    def timezone(timezone: 'TimezoneInstall') -> ProgressStep:
        return ProgressStep(
            name="timezone",
            description=_('Setting timezone'),
            action=timezone.install,
            weight=1.0
        )

    @staticmethod
    def hostname(hostname: 'HostnameInstall') -> ProgressStep:
        return ProgressStep(
            name="hostname",
            description=_('Setting hostname'),
            action=hostname.install,
            weight=1.0
        )

    @staticmethod
    def locale(locale: 'LocaleInstall') -> ProgressStep:
        return ProgressStep(
            name="locale",
            description=_('Setting language and regional standards'),
            action=locale.install,
            weight=1.0
        )

    @staticmethod
    def early_command_in_target(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="early_command_in_target",
            description=_('Run user commands in the target system'),
            action=disk.run_early_command_in_target,
            weight=1.0
        )

    @staticmethod
    def composit_manager(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="composit",
            description=_('Installing selected components'),
            action=disk.enable_composit_manager,
            weight=1.0
        )

    @staticmethod
    def tasks(tasks: 'TasksInstall') -> ProgressStep:
        return ProgressStep(
            name="tasks",
            description=_('Installing selected components'),
            action=tasks.install,
            weight=40.0
        )

    @staticmethod
    def bootloader(grub: 'GrubInstall') -> ProgressStep:
        return ProgressStep(
            name="bootloader",
            description=_('Bootloader installation'),
            action=grub.install,
            weight=1.0
        )

    @staticmethod
    def additional_packages(additional_packages: 'AdditionalPackagesInstall') -> ProgressStep:
        return ProgressStep(
            name="additional_packages",
            description=_('Installing additional packages'),
            action=additional_packages.install,
            weight=1.0
        )

    @staticmethod
    def product_package(product_package: 'ProductPackageInstall') -> ProgressStep:
        return ProgressStep(
            name="product_package",
            description=_('Installing selected components'),
            action=product_package.install,
            weight=1.0,
            hold=True
        )

    @staticmethod
    def user(user: 'UserSetup', additional_users: 'AdditionalUsersSetup') -> ProgressStep:
        def action():
            user.setup()
            additional_users.setup()

        return ProgressStep(
            name="users",
            description=_('Creating users'),
            action=action,
            weight=1.0,
            hold=True
        )

    @staticmethod
    def system_mode(security: 'SecurityInstall', disk: 'DiskInstall') -> ProgressStep:
        def action():
            security.apply_system_mode()
            disk.run_postinstall()

        return ProgressStep(
            name="system_mode",
            description=_('Finalizing installation'),
            action=action,
            weight=4.0,
            hold=True
        )

    @staticmethod
    def finalize(network_manager: 'NetworkManagerInstall', oem: 'OEMInstall', layout: 'LayoutInstall',
                 tasks: 'TasksInstall', ntp: 'NtpInstall',
                 nfs_install: 'NfsInstall') -> ProgressStep:
        def action():
            network_manager.install()
            oem.install()
            layout.install()
            tasks.run_hooks()
            ntp.install()
            nfs_install.install()

        return ProgressStep(
            name="finalize",
            description=_('Finalizing installation'),
            action=action,
            weight=1
        )

    @staticmethod
    def kscreen_install(kscreen_manager: 'KScreenManagerInstall') -> ProgressStep:
        return ProgressStep(
            name="kscreen",
            description=_('Finalizing installation'),
            action=kscreen_manager.install,
            weight=1
        )

    @staticmethod
    def security_settings(security: 'SecurityInstall') -> ProgressStep:
        return ProgressStep(
            name="security_settings",
            description=_('Finalizing installation'),
            action=security.apply_security_features,
            weight=2.0,
            hold=True
        )

    @staticmethod
    def handle_imsm(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="handle_imsm",
            description=_('Finalizing installation'),
            action=disk.handle_imsm,
            weight=1.0
        )

    @staticmethod
    def create_swap_file(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="swap_file",
            description=_('Finalizing installation'),
            action=disk.create_swapfile,
            weight=1.0
        )

    @staticmethod
    def write_resume(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="write_resume",
            description=_('Finalizing installation'),
            action=disk.write_resume,
            weight=1.0
        )

    @staticmethod
    def update_grub(disk: 'DiskInstall'):
        return ProgressStep(
            name="bootloader",
            description=_('Finalizing installation'),
            action=disk.update_grub,
            weight=1.0
        )

    @staticmethod
    def finalize_stage_two(disk: 'DiskInstall') -> ProgressStep:
        def action():
            disk.update_initramfs()
            disk.run_late_command()
            disk.copy_uuid_system_part()
            disk.save_logs_at_finish()
            disk.cleanup()
            disk.undo_fix_apt_gpg_skew_clock()
            disk.create_symbolic_cdrom()
            disk.plymouth_activate()

        return ProgressStep(
            name="finalize_stage_two",
            description=_('Finalizing installation'),
            action=action,
            weight=1.0,
            hold=True
        )

    @staticmethod
    def remove_eatmydata(disk: 'DiskInstall') -> ProgressStep:
        def action():
            disk.remove_installer_gpg_keys()
            disk.remove_eatmydata()

        return ProgressStep(
            name="remove_eatmydata",
            description=_('Finalizing installation'),
            action=action,
            weight=1.0
        )

    @staticmethod
    def umount(disk: 'DiskInstall') -> ProgressStep:
        def action():
            disk.umount_filesystems()
            disk.uncheck_liveiso()
            disk.umount()

        return ProgressStep(
            name="umount",
            description=_('Finalizing installation'),
            action=action,
            weight=1.0
        )

    @staticmethod
    def reboot(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="reboot",
            description=_('Finalizing installation'),
            action=disk.reboot,
            weight=1.0
        )

    @staticmethod
    def mount_parsecfs(security: 'SecurityInstall') -> ProgressStep:
        return ProgressStep(
            name="mount_parsecfs",
            description=_('Mount parsecfs for setup security features'),
            action=security.mount_parsecfs,
            weight=1.0,
            hold=True
        )

    @staticmethod
    def copy_extra_source(disk: 'DiskInstall') -> ProgressStep:
        def action():
            disk.copy_dir_contents_to_target_system()
            disk.copy_extra_source_disk_to_system_after_install()

        return ProgressStep(
            name="copy_extra_source",
            description=_('Copy extra source to target system'),
            action=action,
            weight=1.0
        )

    @staticmethod
    def update_cd_repo_in_target(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="update_cd_repo_in_target",
            description=_('Update cd repo in target system'),
            action=disk.update_cd_repo_in_target,
            weight=1.0
        )

    @staticmethod
    def system_to_btrfs(disk: 'DiskInstall') -> ProgressStep:
        return ProgressStep(
            name="system_to_btrfs",
            description=_('Move system to btrfs subvolume'),
            action=disk.system_transfer_btrfs_subvolume,
            weight=1.0
        )
