from astra_installer.settings.manager import SettingsManager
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
from astra_installer.setup.common.product_package import ProductPackageInstall
from astra_installer.setup.common.security import SecurityInstall
from astra_installer.setup.common.setup_builder import InstallationBuilder, StepFactory
from astra_installer.setup.common.skipper import skip_steps
from astra_installer.setup.common.system_locale import LocaleInstall
from astra_installer.setup.common.tasks import TasksInstall
from astra_installer.setup.common.timezone import TimezoneInstall
from astra_installer.setup.common.user_setup import UserSetup
from astra_installer.setup.common.rescue_mode import RescueModeInstall


class Setup:
    def __init__(self) -> None:
        self.disk = DiskInstall()
        self.tasks = TasksInstall()
        self.additional_packages = AdditionalPackagesInstall()
        self.product_package = ProductPackageInstall()
        self.security = SecurityInstall()
        self.timezone = TimezoneInstall()
        self.ntp = NtpInstall()
        self.network_manager = NetworkManagerInstall()
        self.kscreen_manager = KScreenManagerInstall()
        self.hostname = HostnameInstall()
        self.layout = LayoutInstall()
        self.locale = LocaleInstall()
        self.user = UserSetup()
        self.additional_users = AdditionalUsersSetup()
        self.nfs_install = NfsInstall()
        self.oem = OEMInstall()
        self.grub = GrubInstall(manager=SettingsManager)
        self.rescue = RescueModeInstall(manager=SettingsManager)

    def _create_steps(self):
        return (
            InstallationBuilder()
            .add_step(StepFactory.time_sync(self.ntp))
            .add_step(StepFactory.kscreen_save(self.kscreen_manager))
            .add_step(StepFactory.early_command(self.disk))
            .add_step(StepFactory.partition(self.disk))
            .add_step(StepFactory.mount(self.disk))
            .add_step(StepFactory.debootstrap(self.disk))
            .add_step(StepFactory.chroot(self.disk))
            .add_step(StepFactory.install_default_answers(self.tasks))
            .add_step(StepFactory.write_configs(self.disk))
            .add_step(StepFactory.timezone(self.timezone))
            .add_step(StepFactory.hostname(self.hostname))
            .add_step(StepFactory.locale(self.locale))
            .add_step(StepFactory.early_command_in_target(self.disk))
            .add_step(StepFactory.composit_manager(self.disk))
            .add_step(StepFactory.tasks(self.tasks))
            .add_step(StepFactory.copy_extra_source(self.disk))
            .add_step(StepFactory.mount_parsecfs(self.security))
            .add_step(StepFactory.create_swap_file(self.disk))
            .add_step(StepFactory.bootloader(self.grub))
            .add_step(StepFactory.rescue_install(self.rescue))
            .add_step(StepFactory.additional_packages(self.additional_packages))
            .add_step(StepFactory.product_package(self.product_package))
            .add_step(StepFactory.user(self.user, self.additional_users))
            .add_step(StepFactory.write_resume(self.disk))
            .add_step(StepFactory.system_mode(self.security, self.disk))
            .add_step(
                StepFactory.finalize(
                    self.network_manager, self.oem, self.layout, self.tasks, self.ntp, self.nfs_install
                )
            )
            .add_step(StepFactory.kscreen_install(self.kscreen_manager))
            .add_step(StepFactory.update_cd_repo_in_target(self.disk))
            .add_step(StepFactory.security_settings(self.security))
            .add_step(StepFactory.handle_imsm(self.disk))
            .add_step(StepFactory.update_grub(self.disk))
            .add_step(StepFactory.finalize_stage_two(self.disk))
            .add_step(StepFactory.remove_eatmydata(self.disk))
            .add_step(StepFactory.umount(self.disk))
            .add_step(StepFactory.system_to_btrfs(self.disk))
            .add_step(StepFactory.reboot(self.disk))
            .skip_steps(skip_steps())
            .build()
        )

    def setup(self) -> None:
        installer = self._create_steps()
        success = installer.execute(SettingsManager.installation_modes.exit_with_code)
        if not success:
            self.ntp.restore_config()
