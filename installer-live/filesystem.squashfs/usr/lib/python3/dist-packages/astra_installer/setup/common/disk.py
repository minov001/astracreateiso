import os
from distutils.dir_util import copy_tree
from pathlib import Path
from shutil import copyfile, copytree
from socket import gethostname
from typing import Optional, Dict

from aptsources import sourceslist

from astra_installer.commands import Chroot, run_command, run_debootstrap, safe_exec, RunCommandException, remove_folder
from astra_installer.logs.logger import Logger
from astra_installer.logs.system_log_saver import SystemLogSaver
from astra_installer.settings.autoinstall_config import AutoinstallConfigSaver
from astra_installer.settings.kernel_params import KernelParams
from astra_installer.settings.manager import SettingsManager
from astra_installer.setup.common.posintst_actions import PostInstall
from astra_installer.utils import Utils


class DiskInstall:
    def __init__(self) -> None:
        self.chroot = Chroot(SettingsManager.disk.target_path)
        self.__hostname_dumped = gethostname()

    def save_logs_at_start(self) -> None:
        Logger.log('Collecting system info and logs')
        run_command('parted -sl', expect_success=False)
        SystemLogSaver.save_logs('/var/log/astra-installer/start')
        SettingsManager.log_selected_settings()

    def save_preseed_at_start(self) -> None:
        try:
            config = SettingsManager.dump_selected_settings()
            AutoinstallConfigSaver.save(config)
        except OSError as e:
            Logger.log(f'Could not save preseed config {e}')
        except AttributeError as e:
            Logger.log(f'Could not save preseed config {e}')

    def create_partitions(self) -> None:
        self.save_logs_at_start()
        self.save_preseed_at_start()

        Logger.log('Creating partitions')
        SettingsManager.storage().kickstart_storage_module.storage.synchronize()
        SettingsManager.storage().current_template.storage_state.apply()

    def mount_partitions(self) -> None:
        Logger.log('Mounting partitions')
        SettingsManager.storage().kickstart_storage_module.storage.synchronize()
        mount_data = SettingsManager.storage().current_template.storage_state.mounting_partitions()
        mount_data = sorted(mount_data, key=lambda item: item.mountpoint)
        target_path = SettingsManager.disk.target_path.rstrip('/')
        run_command(f'mkdir -p {target_path}')

        for data in mount_data:
            mountpoint = '{target_path}/{mountpoint}'.format(
                target_path=target_path, mountpoint=data.mountpoint.lstrip('/')
            )
            run_command(f'mkdir -p {mountpoint}')
            run_command(f'mount {data.target} {mountpoint}')

    def __umount_partitions(self) -> None:
        Logger.log('Unmounting partitions')
        mount_data = SettingsManager.storage().current_template.storage_state.mounting_partitions()
        mount_data = sorted(mount_data, key=lambda item: item.mountpoint)
        target_path = SettingsManager.disk.target_path.rstrip('/')

        for data in mount_data:
            mountpoint = '{target_path}/{mountpoint}'.format(
                target_path=target_path, mountpoint=data.mountpoint.lstrip('/')
            )
            run_command(f'umount -R {mountpoint}')

    def enable_composit_manager(self) -> None:
        selected_features = {feature.ident for feature in SettingsManager.security.selected_features()}
        if 'custom-enable-composit' in selected_features:
            has_fly_task = any(task.ident == 'Fly' for task in SettingsManager.components.components)
            path = self.chroot.path(Utils.get_tmp_dir())
            composit_manager_dir = Utils.get_path_tmp_dir() / 'composit-manager-enabled'
            if os.path.exists(composit_manager_dir) and has_fly_task:
                run_command(f'cp {composit_manager_dir} {path}')
                Logger.log('Composit manager enabled')

    def debootstrap(self) -> None:
        Logger.log('Running debootstrap')
        arguments = [
            '--no-check-gpg',
            f'--arch={SettingsManager.systeminfo.arch}',
            f'--components={SettingsManager.disk.debootstrap.components.replace(" ", ",")}',
            SettingsManager.disk.debootstrap.suite,
            SettingsManager.disk.target_path,
            SettingsManager.disk.debootstrap.url,
        ]
        run_debootstrap(arguments, SettingsManager.disk.use_eatmydata)

    def mount_filesystems(self) -> None:
        Logger.log('Mounting host filesystems inside chroot')
        run_command(f'mount --types proc /proc {SettingsManager.disk.target_path}/proc')
        run_command(f'mount --bind /sys {SettingsManager.disk.target_path}/sys')
        run_command(f'mount --make-rslave {SettingsManager.disk.target_path}/sys')
        run_command(f'mount --bind /dev {SettingsManager.disk.target_path}/dev')
        run_command(f'mount --make-rslave {SettingsManager.disk.target_path}/dev')
        run_command(f'mount --bind /run {SettingsManager.disk.target_path}/run')
        run_command(f'mount --make-rslave {SettingsManager.disk.target_path}/run')
        run_command(
            f'mount -t efivarfs none {SettingsManager.disk.target_path}/sys/firmware/efi/efivars', expect_success=False
        )

    def mount_nfs(self) -> None:
        if not SettingsManager.nfs_settings:
            return
        if SettingsManager.nfs_settings.enabled:
            Logger.log('Mount nfs filesystems inside chroot')
            update_path = Path(SettingsManager.disk.target_path)
            new_path = update_path / SettingsManager.nfs_settings.host_mount_path.lstrip('/')
            run_command(f'mkdir -p {new_path}')
            run_command(f'mount --bind {SettingsManager.nfs_settings.host_mount_path} {new_path}')
            run_command(f'mount --make-rslave {new_path}')

    def umount_filesystems(self) -> None:
        Logger.log('Unmounting host filesystems inside chroot')
        run_command(f'umount -R {SettingsManager.disk.target_path}/sys/firmware/efi/efivars', expect_success=False)
        run_command(f'umount -R {SettingsManager.disk.target_path}/run', expect_success=False)
        run_command(f'umount -R {SettingsManager.disk.target_path}/dev', expect_success=False)
        run_command(f'umount -R {SettingsManager.disk.target_path}/sys', expect_success=False)
        run_command(f'umount -R {SettingsManager.disk.target_path}/proc', expect_success=False)

    @staticmethod
    def make_sources_entry(url: str, name: str) -> str:
        return f'deb {url} {name} main contrib non-free'

    def copy_overrides(self, dirname: str) -> None:
        Logger.log('Copying files')
        overrides_dir = os.path.join(SettingsManager.systeminfo.scripts_path, dirname)
        if os.path.isdir(overrides_dir):
            copy_tree(overrides_dir, self.chroot.path('/'))

    def write_sources(self) -> None:
        Logger.log('Writing sources.list')
        # TODO: implement support for both raw sources.list strings and url-only strings
        sources = [source.full_url for source in SettingsManager.disk.sources]

        try:
            cdrom_path = run_command("mount | grep /dev/sr0 | awk '{print $3}'").stdout[0]
        except (RunCommandException, IndexError):
            cdrom_path = None
        if not cdrom_path or (
            cdrom_path not in SettingsManager.disk.custom_source.url
            and not SettingsManager.disk.custom_source.is_cdrom()
        ):
            sources.append(SettingsManager.disk.custom_source.full_url)
        if sources:
            if (
                SettingsManager.disk.debootstrap.full_url not in sources
                and not SettingsManager.disk.debootstrap.is_cdrom()
            ):
                sources.append(SettingsManager.disk.debootstrap.full_url)
            self.chroot.create_file('/etc/apt/sources.list', '\n'.join(sources))
        try:
            SettingsManager.disk.gpg_keys.save_keyrings(SettingsManager.disk.target_path)
        except Exception as error:
            Logger.log(f'Error while writing gpg keys: {error}')

    def add_cdrom(self) -> None:
        if SettingsManager.disk.debootstrap.is_local_and_exists:
            Logger.log('Adding cdrom')
            run_command(f'mkdir -p {SettingsManager.disk.target_path}/media/cdrom')
            run_command(
                f'mount --bind {SettingsManager.disk.debootstrap.path} {SettingsManager.disk.target_path}/media/cdrom'
            )
            self.chroot.run_command('apt-cdrom add --no-mount')
            if SettingsManager.disk.override_sources:
                self.__replace_sources()

    def prepare_apt(self) -> None:
        Logger.log('Preparing apt')
        self.chroot.apt_get_update()
        self.chroot.apt_get_dist_upgrade()
        # busybox нужен для генерации initramfs, проявляется при установке с базовыми средствами
        self.chroot.apt_get_install(['locales', 'busybox', 'tasksel'])

    def prepare_eatmydata(self) -> None:
        Logger.log('Preparing eatmydata')
        if (
            SettingsManager.disk.use_eatmydata
            and SettingsManager.systeminfo.arch == 'amd64'
            and not SettingsManager.systeminfo.oem
        ):
            run_command('mkdir -p /eatmydata')
            run_command('cp /usr/lib/x86_64-linux-gnu/libeatmydata* /eatmydata')
            run_command(f'mkdir -p {SettingsManager.disk.target_path}/eatmydata')
            run_command(f'mount --rbind /eatmydata {SettingsManager.disk.target_path}/eatmydata')
            run_command(f'mount --make-rslave {SettingsManager.disk.target_path}/eatmydata')
            os.environ['LD_LIBRARY_PATH'] = '/eatmydata'
            os.environ['LD_PRELOAD'] = 'libeatmydata.so'

    def make_chroot(self) -> None:
        Logger.log('Prepairing chrooted environment')
        self.mount_filesystems()
        self.mount_nfs()
        self.copy_overrides('preinst_overrides')
        self.write_sources()
        self.prepare_eatmydata()
        self.add_cdrom()
        self.fix_apt_gpg_skew_clock()
        self.prepare_apt()

    def write_configs(self) -> None:
        Logger.log('Writing storage configs')
        SettingsManager.storage().current_template.storage_state.write_configs()

    def finalize(self) -> None:
        Logger.log('Finalizing installation')
        self.copy_overrides('postinst_overrides')
        self.write_resume()
        self.update_grub()
        self.update_initramfs()
        self.run_late_command()
        self.save_logs_at_finish()
        self.cleanup()
        self.undo_fix_apt_gpg_skew_clock()
        self.create_symbolic_cdrom()
        self.plymouth_activate()
        self.handle_imsm()
        self.remove_installer_gpg_keys()
        self.remove_eatmydata()
        self.umount_filesystems()
        # Disable this so it is block by BT-95831
        # TODO: change using GLib to pydbus in all project
        # self.uncheck_liveiso()
        self.umount()
        self.reboot()

    def handle_imsm(self) -> None:
        # For some reason we should write script as late as we can
        from astra_installer.settings.tasks import TasksSetting

        if SettingsManager.storage().kickstart_storage_module.partitioning_module.storage.fsset.write_imsm_assembling_script(  # noqa: E501
            SettingsManager.disk.target_path, SettingsManager.components.trycast(TasksSetting).hooks_path
        ):
            Logger.log('Write IMSM assembling script')
            self.chroot.run_command('update-initramfs -u')

    def run_postinstall(self) -> None:
        PostInstall().install()

    def __replace_sources(self) -> None:
        sources_list = '/etc/apt/sources.list'
        with open(SettingsManager.disk.target_path + sources_list) as file:
            old_data = file.readlines()

        new_data = []
        for row in old_data:
            for item in SettingsManager.disk.override_sources:
                repo_name = item.get('source', '').strip()
                if repo_name and repo_name in row:
                    components = item.get('components', '')
                    entry = sourceslist.SourceEntry(row)
                    entry.comps = components.split(' ')
                    row = entry.str()
            new_data.append(row)

        with open(SettingsManager.disk.target_path + sources_list, 'w') as file:
            file.write(''.join(new_data))

    def write_resume(self) -> None:
        Logger.log('Writing resume device')
        swap_devices = (
            SettingsManager.storage().current_template.storage_state.partition_module.storage.fsset.swap_devices
        )
        if swap_devices:
            resume_device = max(swap_devices, key=lambda x: x.size)
            resume_conf = f'RESUME={resume_device.fstab_spec}'
            # disable resume swap device for swapfile for update-initramfs without errors
            if (
                resume_device._type == 'file'
                and SettingsManager.storage().current_template.storage_state.swap.file.is_enabled
            ):
                resume_conf = '#' + resume_conf
            self.chroot.create_file('/etc/initramfs-tools/conf.d/resume', resume_conf)

    def run_late_command(self) -> None:
        Logger.log('Running late command')
        spargs = {'env': self.__get_updated_env_vars()}
        safe_exec(run_command, SettingsManager.disk.late_command, spargs=spargs)
        safe_exec(self.chroot.run_command, SettingsManager.disk.late_command_in_target, spargs=spargs)

    def update_grub(self) -> None:
        Logger.log('Updating grub')
        self.chroot.run_command('update-grub')

    def update_initramfs(self, kernel: Optional[str] = None) -> None:
        Logger.log('Updating initramfs')
        self.chroot.run_command('update-initramfs -u -k {}'.format(kernel if kernel else 'all'))

    def save_logs_at_finish(self) -> None:
        Logger.log('Collecting system info and logs')
        target = SettingsManager.disk.target_path
        SystemLogSaver.save_logs('/var/log/astra-installer/finish')
        copyfile(Logger.file, f'{target}/var/log/astra-installer.log')
        copytree('/var/log/astra-installer', f'{target}/var/log/astra-installer')
        safe_exec(copyfile, '/var/log/astra-installer-preseed.yaml', f'{target}/var/log/astra-installer-preseed.yaml')

    def cleanup(self) -> None:
        Logger.log('Cleaning up installed system')
        self.chroot.run_command('apt-get clean')

    def umount(self) -> None:
        Logger.log('Unmounting filesystems')
        target = SettingsManager.disk.target_path
        if SettingsManager.disk.debootstrap.is_local_and_exists:
            run_command(f'umount {target}/media/cdrom', expect_success=False)
        run_command(f'umount -R {target}', expect_success=False)

    def reboot(self) -> None:
        if SettingsManager.disk.reboot_after_install:
            Utils.reboot()

    @staticmethod
    def remove_eatmydata() -> None:
        target = f'{SettingsManager.disk.target_path}/eatmydata'
        run_command(f'umount -R {target}', expect_success=False)
        remove_folder(target)
        remove_folder('/eatmydata')

    def fix_apt_gpg_skew_clock(self) -> None:
        self.chroot.create_file(
            '/etc/apt/apt.conf.d/00IgnoreTimeConflict', 'Acquire::gpgv::Options { "--ignore-time-conflict"; };'
        )

    def undo_fix_apt_gpg_skew_clock(self) -> None:
        self.chroot.remove_file('/etc/apt/apt.conf.d/00IgnoreTimeConflict')

    def create_symbolic_cdrom(self) -> None:
        target_folder = '/media/cdrom'
        target_symlink = '/media/cdrom0'
        # failback: create /media/cdrom if it's not exist (actual for network install)
        if not self.chroot.is_file_exists(target_folder):
            self.chroot.create_folder(target_folder)
        self.chroot.run_command(f'ln -s {target_folder} {target_symlink}')

    def plymouth_activate(self) -> None:
        target = SettingsManager.disk.target_path
        if self.chroot.is_file_exists('/usr/share/plymouth/themes/astra-theme'):
            # edit grub config file
            try:
                default_grub_path = f'{target}/etc/default/grub'
                with open(default_grub_path, 'r') as grub_config:
                    lines = grub_config.readlines()
                    lines = [line.replace('quiet', 'quiet splash') for line in lines]
                Utils.safe_write_file(default_grub_path, ''.join(lines))
            except (FileNotFoundError, OSError) as e:
                Logger.log(str(e))
            # set current theme
            self.chroot.run_command('plymouth-set-default-theme -R astra-theme')
            # dirty hack for logo
            if self.chroot.is_file_exists('/usr/share/plymouth/debian-logo_orig.png'):
                copyfile(
                    f'{target}/usr/share/plymouth/debian-logo_orig.png', f'{target}/usr/share/plymouth/debian-logo.png'
                )
            self.chroot.run_command('update-grub2')
            self.chroot.run_command('update-initramfs -u')

    def create_swapfile(self) -> None:
        target_path = SettingsManager.disk.target_path.rstrip('/')
        # create swapfile only after mounting partition to target_path
        SettingsManager.storage().current_template.storage_state.create_swapfile(root_path=target_path)
        self.write_configs()

    def run_early_command(self) -> None:
        Logger.log('Running early command')
        spargs = {'env': self.__get_updated_env_vars()}
        safe_exec(run_command, SettingsManager.disk.early_command, spargs=spargs)

    def run_early_command_in_target(self) -> None:
        Logger.log('Running early command in target system')
        spargs = {'env': self.__get_updated_env_vars()}
        safe_exec(self.chroot.run_command, SettingsManager.disk.early_command_in_target, spargs=spargs)

    def uncheck_liveiso(self) -> None:
        # diconnect signal for LiveISO status checker
        if SettingsManager.disk.live_iso_status_checker.drive_disabled.has_receivers_for(
            SettingsManager.disk.live_iso_status_checker
        ):
            SettingsManager.disk.live_iso_status_checker.drive_disabled.disconnect(
                SettingsManager.disk.live_iso_status_checker
            )
        SettingsManager.disk.live_iso_status_checker.quit()

    @staticmethod
    def __get_updated_env_vars() -> Dict[str, str]:
        custom_env = os.environ.copy()
        custom_env.update(KernelParams().config)
        return custom_env

    def restore_hostname(self) -> None:
        self.chroot.run_command(f'hostname {self.__hostname_dumped}', expect_success=False)

    @staticmethod
    def remove_installer_gpg_keys() -> None:
        SettingsManager.disk.gpg_keys.remove_saved_gpg_files()

    def copy_uuid_system_part(self) -> None:
        selected_features = {feature.ident for feature in SettingsManager.security.selected_features()}
        if 'custom-transfer-system-to-btrfs-subvolume' in selected_features:
            run_command(f'[[ -f "/tmp/uuid-system-part" ]] && rm -f "/tmp/uuid-system-part" || echo ""; [[ -f "/target/tmp/uuid-system-part" ]] && cp -v -f "/target/tmp/uuid-system-part" /tmp/ || exit 0')

    def system_transfer_btrfs_subvolume(self) -> None:
        selected_features = {feature.ident for feature in SettingsManager.security.selected_features()}
        if 'custom-transfer-system-to-btrfs-subvolume' in selected_features:
            Logger.log('System transfer to btrfs subvolume')
            run_command(f'unset LD_PRELOAD; [[ -f "/tmp/uuid-system-part" ]] && eval "/usr/sbin/btrfs-autocreate-subvol.sh -im $([[ -f "/tmp/tsbs-custom-param" ]] && cat /tmp/tsbs-custom-param || echo \'-ceb -neb "astra" -sp "/;@;space_cache=v2,nodiscard,relatime,compress=zstd:5,commit=300;0;" -sp "/home;@home;nodiscard,relatime;0;" -sp "/tmp;@tmp;nodiscard,relatime;1;" -sp "/var/cache;@varcache;nodiscard,noatime;1;" -sp "/var/log;@varlog;nodiscard,noatime;1;" -sp "/var/tmp;@vartmp;nodiscard,relatime;1;" -sp "/swap;@swap;nodiscard,noatime;1;"\')" || exit 0')

    def copy_dir_contents_to_target_system(self) -> None:
        Logger.log('Copy extra source to target system')
        run_command(f'extra_dir="/run/live/medium/extra-source/dir_contents"; [[ -d "$extra_dir" ]] && cd "$extra_dir" || exit 0; cp -R -v -f * "/target/"')

    def copy_extra_source_disk_to_system_after_install(self) -> None:
        Logger.log('Copy extra source to target system')
        run_command(f'extra_file="/run/live/medium/extra-source/after-install.tar.gz"; [[ -f "$extra_file" ]] && cp -f -v "$extra_file" /target/tmp/ || exit 0')
        self.chroot.run_command('extra_file="/tmp/after-install.tar.gz"; [[ -f "$extra_file" ]] && tar xpvfz "$extra_file" -C / || exit 0')

    def update_cd_repo_in_target(self) -> None:
        Logger.log('Update CD repo in target system')
        self.chroot.run_command('apt-cdrom add --no-mount; apt update')
