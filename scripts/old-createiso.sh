#!/bin/bash

shopt -s dotglob

checknum='^[0-9]+$'
checkstring='^[A-Za-zА-Яа-я0-9(),./@_[:space:]-]+$'

#Функция ответа Да/Нет
function yesorno {
  while true; do
    read -p "$infmsg" ynaction
    case $ynaction in
    [Yy])
      ynaction="yes"
      return 0
      ;;
    [Nn])
      echo "$errmsg"
      break
      ;;
    esac
  done
}

function main {

  COLUMNS=1
  PS3="Введите номер: "

  workscriptpath="/opt/createiso"
  repopath="$workscriptpath/repo"
  workpath="$workscriptpath/build"
  debinpath="$workpath/Deb-in"
  deboutpath="$workpath/Deb-out"
  debtemppath="$workpath/Deb-temp"
  isoinpath="$workpath/iso-in"
  isooutpath="$workpath/iso-out"
  isotemppath="$workpath/iso-temp"
  isomountpath="$workscriptpath/isomount"

  usergroup="$(id "$LOGNAME" -gn)"

  listworkdir=("$workscriptpath" "$repopath" "$workpath" "$debinpath" "$deboutpath" "$debtemppath" "$isoinpath" "$isooutpath" "$isotemppath" "$isomountpath")

  for ((i = 0; i < ${#listworkdir[*]}; i++)); do
    if ! [[ "${listworkdir[i]}" =~ $checkstring ]]; then
      echo ""
      echo "Путь содержит запрещенные символы. Допустимые символы: A-Z a-z А-Я а-я 0-9 () , . / @ _ [:space:] -"
      exit 1
    fi
    if ! [[ -d "${listworkdir[i]}" ]]; then
      mkdir -p "${listworkdir[i]}"
      if [[ -d "${listworkdir[i]}" ]]; then
        echo "Каталог создан ${listworkdir[i]}"
        echo ""
        chown "$LOGNAME":"$usergroup" -c -h "${listworkdir[i]}"
        chmod 770 "${listworkdir[i]}"
      else
        echo ""
        echo "Не удалось создать каталог ${listworkdir[i]}"
        exit 1
      fi
    fi
  done

  while true; do
    select actions in "Монтировать iso в $isomountpath" "Отмонтировать iso" "Скопировать содержимое iso в $isotemppath/Новый-каталог" "Добавить настройку Contents в параметры репозитория" "Использовать свои разделы в репозитории" "Скопировать репозиторий в каталог сборки" "Создать файл md5 сумм для репозиториев" "Создать симлмнк stable для репозитория" "Собрать iso (для Debian инсталлятора (ASTRA SE 1.7/1.8))" "Собрать iso (для live инсталлятора (ASTRA SE 1.8))" "Распаковать Deb пакет" "Запаковать Deb пакет" "Распаковать initrd console (для Debian инсталлятора (ASTRA SE 1.7/1.8))" "Запаковать initrd console (для Debian инсталлятора (ASTRA SE 1.7/1.8))" "Распаковать initrd gtk (для Debian инсталлятора (ASTRA SE 1.7/1.8))" "Запаковать initrd gtk (для Debian инсталлятора (ASTRA SE 1.7/1.8))" "Распаковать filesystem.squashfs (для live инсталлятора (ASTRA SE 1.8))" "Запаковать filesystem.squashfs (для live инсталлятора (ASTRA SE 1.8))" "Запуск fly-fm root" "Запуск Double commander root" "Запуск редактора репозиториев (fly-admin-repo) root" "Запуск управления ключами GPG (kgpg) root" "Ввод команды вручную" "Установить isolinux (для сборки Debian инсталлятора (ASTRA SE 1.7/1.8))" "Установить xorriso (для сборки iso)" "Установить grub-pc-bin и squashfs-tools (для сборки live инсталлятора (ASTRA SE 1.8))" "Очистить экран" "Выход"; do

      echo ""
      let num=1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isoinpath"
          readarray -d ';' -t listisoname < <(find ./ -maxdepth 1 -type f | grep -E ".iso$" | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено файлов: ${#listisoname[*]}"
          if [ ${#listisoname[*]} -gt "0" ]; then
            select isoname in "${listisoname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisoname[*]}" ]]; then
                  infmsg="Смонтировать iso $isoinpath/$isoname? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    umount -l "$isomountpath/"
                    mount "$isoinpath/$isoname" "$isomountpath/"
                  fi
                  echo ""
                  break 2
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        umount -l "$isomountpath/"
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          isotempdirname=""
          while ! [[ "$isotempdirname" =~ $checkstring ]] || [[ -z "$isotempdirname" ]]; do
            read -p 'Введите имя нового каталога: ' isotempdirname
          done
          cd "$isomountpath"
          if [[ -n "$(ls -1)" ]]; then
            mkdir -p "$isotemppath/$isotempdirname"
            cp -R -v -f * "$isotemppath/$isotempdirname"
          else
            echo "Каталог $isomountpath пуст"
          fi
          cd "$workpath"
          sleep 5s
          echo "Завершено"
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$repopath"
          readarray -d ';' -t listreponame < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listreponame[*]}"
          if [ ${#listreponame[*]} -gt "0" ]; then
            select reponame in "${listreponame[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listreponame[*]}" ]]; then
                  infmsg="Выбран репозиторий $reponame. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -f "$repopath/$reponame/conf/distributions" ]]; then
                      if [[ -z "$(cat "$repopath/$reponame/conf/distributions" | grep -E '^Contents:')" ]]; then
                        sed -i -s '$a Contents: . .gz' "$repopath/$reponame/conf/distributions"
                      else
                        sed -i "/^Contents:/c\Contents: . .gz" "$repopath/$reponame/conf/distributions"
                      fi
                      echo ""
                      break 2
                    else
                      echo "Не найден файл $repopath/$reponame/conf/distributions"
                      break 2
                    fi
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$repopath"
          readarray -d ';' -t listreponame < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listreponame[*]}"
          if [ ${#listreponame[*]} -gt "0" ]; then
            select reponame in "${listreponame[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listreponame[*]}" ]]; then
                  infmsg="Выбран репозиторий $reponame. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -f "$repopath/$reponame/conf/distributions" ]]; then
                      read -p 'Введите имена всех используемых разделов через пробел: ' repoparts
                      sed -i "/^Components:/c\Components: $repoparts" "$repopath/$reponame/conf/distributions"
                      sed -i "/^UDebComponents:/c\UDebComponents: $repoparts" "$repopath/$reponame/conf/distributions"
                      reprepro --basedir "$repopath/$reponame" clearvanished
                      echo ""
                      break 2
                    else
                      echo "Не найден файл $repopath/$reponame/conf/distributions"
                      break 2
                    fi
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$repopath"
          readarray -d ';' -t listreponame < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listreponame[*]}"
          if [ ${#listreponame[*]} -gt "0" ]; then
            select reponame in "${listreponame[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listreponame[*]}" ]]; then
                  infmsg="Выбран репозиторий $reponame. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    cd "$isotemppath"
                    readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
                    cd "$workpath"
                    echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
                    if [ ${#listisotempdirname[*]} -gt "0" ]; then
                      select isotempdirname in "${listisotempdirname[@]}"; do

                        if [[ "$REPLY" =~ $checknum ]]; then
                          if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                            infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                            errmsg="Пропуск"
                            yesorno
                            if [[ "$ynaction" = "yes" ]]; then
                              rm -f -R -v "$isotemppath/$isotempdirname/dists"
                              rm -f -R -v "$isotemppath/$isotempdirname/pool"
                              cp -R -f -v "$repopath/$reponame/dists" "$isotemppath/$isotempdirname"
                              cp -R -f -v "$repopath/$reponame/pool" "$isotemppath/$isotempdirname"
                              echo ""
                              break 3
                            fi
                          fi
                        fi
                      done
                    fi
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    cd "$isotemppath/$isotempdirname/dists"
                    find -type f -exec md5sum "{}" + >"$isotemppath/$isotempdirname/md5sum.txt"
                    cd "$isotemppath/$isotempdirname/pool"
                    find -type f -exec md5sum "{}" + >>"$isotemppath/$isotempdirname/md5sum.txt"
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -d "$isotemppath/$isotempdirname/dists" ]]; then
                      cd "$isotemppath/$isotempdirname/dists"
                      readarray -d ';' -t listreponames < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
                      cd "$workpath"
                      echo "Обнаружено каталогов: ${#listreponames[*]}"
                      if [ ${#listreponames[*]} -gt "0" ]; then
                        select reponames in "${listreponames[@]}"; do

                          if [[ "$REPLY" =~ $checknum ]]; then
                            if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listreponames[*]}" ]]; then
                              infmsg="Выбран репозиторий $reponames. Продолжить? [y/n]: "
                              errmsg="Пропуск"
                              yesorno
                              if [[ "$ynaction" = "yes" ]]; then
                                ln -sf "$isotemppath/$isotempdirname/dists/$reponames" "$isotemppath/$isotempdirname/dists/stable"
                                echo ""
                                break 3
                              fi
                            fi
                          fi
                        done
                      fi
                    fi
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          if [[ -z "$(which xorriso 2>/dev/null)" ]] || ! [[ -f "/usr/lib/ISOLINUX/isohdpfx.bin" ]]; then
            echo "Не найден исполняемый файл xorriso или файл /usr/lib/ISOLINUX/isohdpfx.bin. Установите необходимые пакеты xorriso и isolinux. Статус:
    xorriso - $([ -z "$(which xorriso 2>/dev/null)" ] && echo "Найден" || echo "Не найден")
    /usr/lib/ISOLINUX/isohdpfx.bin - $([ -f "/usr/lib/ISOLINUX/isohdpfx.bin" ] && echo "Найден" || echo "Не найден")"
          else
            cd "$isotemppath"
            readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
            cd "$workpath"
            echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
            if [ ${#listisotempdirname[*]} -gt "0" ]; then
              select isotempdirname in "${listisotempdirname[@]}"; do

                if [[ "$REPLY" =~ $checknum ]]; then
                  if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                    infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                    errmsg="Пропуск"
                    yesorno
                    if [[ "$ynaction" = "yes" ]]; then
                      nameiso=""
                      while ! [[ "$nameiso" =~ $checkstring ]] || [[ -z "$nameiso" ]]; do
                        read -p 'Введите имя iso (без расширения .iso): ' nameiso
                      done
                      cd "$isotemppath/$isotempdirname/"
                      xorriso -as mkisofs -o "$isooutpath/$nameiso.iso" -R -r -joliet -joliet-long -partition_cyl_align "off" -iso-level 4 -full-iso9660-filenames -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin -c isolinux/boot.cat -b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table -eltorito-alt-boot -e boot/grub/efi.img -no-emul-boot -isohybrid-gpt-basdat "$isotemppath/$isotempdirname/"
                      cd "$workpath"
                      echo ""
                      break 2
                    fi
                  fi
                fi
              done
            fi
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          if [[ -z "$(which xorriso 2>/dev/null)" ]] || ! [[ -f "/usr/lib/grub/i386-pc/boot_hybrid.img" ]]; then
            echo "Не найден исполняемый файл xorriso или файл /usr/lib/grub/i386-pc/boot_hybrid.img. Установите необходимые пакеты xorriso и grub-pc-bin. Статус:
    xorriso - $([ -z "$(which xorriso 2>/dev/null)" ] && echo "Найден" || echo "Не найден")
    /usr/lib/grub/i386-pc/boot_hybrid.img - $([ -f "/usr/lib/grub/i386-pc/boot_hybrid.img" ] && echo "Найден" || echo "Не найден")"
          else
            cd "$isotemppath"
            readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
            cd "$workpath"
            echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
            if [ ${#listisotempdirname[*]} -gt "0" ]; then
              select isotempdirname in "${listisotempdirname[@]}"; do

                if [[ "$REPLY" =~ $checknum ]]; then
                  if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                    infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                    errmsg="Пропуск"
                    yesorno
                    if [[ "$ynaction" = "yes" ]]; then
                      if [[ -d "$isotemppath/$isotempdirname/live/squashfs-root" ]]; then
                        infmsg="Удалить каталог $isotemppath/$isotempdirname/live/squashfs-root? [y/n]: "
                        errmsg="Пропуск"
                        yesorno
                        if [[ "$ynaction" = "yes" ]]; then
                          rm -f -R -v "$isotemppath/$isotempdirname/live/squashfs-root"
                        fi
                      fi

                      if [[ -f "$isotemppath/$isotempdirname/live/filesystem1.squashfs" ]]; then
                        infmsg="Удалить файл $isotemppath/$isotempdirname/live/filesystem1.squashfs? [y/n]: "
                        errmsg="Пропуск"
                        yesorno
                        if [[ "$ynaction" = "yes" ]]; then
                          rm -f -v "$isotemppath/$isotempdirname/live/filesystem1.squashfs"
                        fi
                      fi

                      nameiso=""
                      while ! [[ "$nameiso" =~ $checkstring ]] || [[ -z "$nameiso" ]]; do
                        read -p 'Введите имя iso (без расширения .iso): ' nameiso
                      done
                      cd "$isotemppath/$isotempdirname/"
                      xorriso -as mkisofs -o "$isooutpath/$nameiso.iso" -R -r -joliet -joliet-long -partition_cyl_align "off" -iso-level 4 -full-iso9660-filenames -V 'Astra 1.8_x86-64 amd64' --grub2-mbr '/usr/lib/grub/i386-pc/boot_hybrid.img' --mbr-force-bootable -iso_mbr_part_type 0x83 -eltorito-boot 'boot/grub/bios.img' -eltorito-catalog 'boot/grub/boot.cat' -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info --protective-msdos-label -eltorito-alt-boot -efi-boot-part --efi-boot-image 'boot/grub/bios.img' -e 'EFI/boot/efiboot.img' -no-emul-boot "$isotemppath/$isotempdirname/"
                      cd "$workpath"
                      echo ""
                      break 2
                    fi
                  fi
                fi
              done
            fi

          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$debinpath"
          readarray -d ';' -t listdebname < <(find ./ -maxdepth 1 -type f | grep -E ".deb$" | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено файлов: ${#listdebname[*]}"
          if [ ${#listdebname[*]} -gt "0" ]; then
            select debname in "${listdebname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listdebname[*]}" ]]; then
                  infmsg="Выбран пакет $debname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    dpkg -x "$debinpath/$debname" "$debtemppath/$debname"
                    dpkg -e "$debinpath/$debname" "$debtemppath/$debname/DEBIAN"
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$debtemppath"
          readarray -d ';' -t listdebtemppath < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listdebtemppath[*]}"
          if [ ${#listdebtemppath[*]} -gt "0" ]; then
            select debpath in "${listdebtemppath[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listdebtemppath[*]}" ]]; then
                  infmsg="Выбран каталог для сборки пакета $debpath. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    read -p 'Введите имя нового пакета (без расширения .deb): ' namedeb
                    dpkg -b "$debtemppath/$debpath" "$deboutpath/$namedeb.deb"
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -f "$isotemppath/$isotempdirname/install.amd/initrd.gz" ]]; then
                      gunzip "$isotemppath/$isotempdirname/install.amd/initrd.gz"
                      mkdir -p "$isotemppath/$isotempdirname/install.amd/initrd-extract"
                      cpio -i -d -F "$isotemppath/$isotempdirname/install.amd/initrd" -D "$isotemppath/$isotempdirname/install.amd/initrd-extract"
                      echo "Создан каталог $isotemppath/$isotempdirname/install.amd/initrd-extract. Измените в нем файл preseed.cfg"
                    else
                      echo "Не найден файл $isotemppath/$isotempdirname/install.amd/initrd.gz"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -d "$isotemppath/$isotempdirname/install.amd/initrd-extract" ]]; then
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/initrd"
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/initrd.gz"
                      cd "$isotemppath/$isotempdirname/install.amd/initrd-extract"
                      find . | cpio -o -H newc >"$isotemppath/$isotempdirname/install.amd/initrd"
                      gzip "$isotemppath/$isotempdirname/install.amd/initrd"
                      cd "$workpath"
                      rm -f -R -v "$isotemppath/$isotempdirname/install.amd/initrd-extract"
                    else
                      echo "Не найден каталог $isotemppath/$isotempdirname/install.amd/initrd-extract"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -f "$isotemppath/$isotempdirname/install.amd/gtk/initrd.gz" ]]; then
                      gunzip "$isotemppath/$isotempdirname/install.amd/gtk/initrd.gz"
                      mkdir -p "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"
                      cpio -i -d -F "$isotemppath/$isotempdirname/install.amd/gtk/initrd" -D "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"
                      echo "Создан каталог $isotemppath/$isotempdirname/install.amd/gtk/initrd-extract. Измените в нем файл preseed.cfg"
                    else
                      echo "Не найден файл $isotemppath/$isotempdirname/install.amd/gtk/initrd.gz"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -d "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract" ]]; then
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/gtk/initrd"
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/gtk/initrd.gz"
                      cd "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"
                      find . | cpio -o -H newc >"$isotemppath/$isotempdirname/install.amd/gtk/initrd"
                      gzip "$isotemppath/$isotempdirname/install.amd/gtk/initrd"
                      cd "$workpath"
                      rm -f -R -v "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"
                    else
                      echo "Не найден каталог $isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -d "$isotemppath/$isotempdirname/live" ]]; then
                      if [[ -f "$isotemppath/$isotempdirname/live/filesystem.squashfs" ]]; then
                        cd "$isotemppath/$isotempdirname/live/"
                        unsquashfs "$isotemppath/$isotempdirname/live/filesystem.squashfs"
                        mv "$isotemppath/$isotempdirname/live/filesystem.squashfs" "$isotemppath/$isotempdirname/live/filesystem1.squashfs"
                        echo "Когда вы сформируете новый файл $isotemppath/$isotempdirname/live/filesystem.squashfs, удалите резервный файл $isotemppath/$isotempdirname/live/filesystem1.squashfs и каталог $isotemppath/$isotempdirname/live/squashfs-root перед сборкой iso"
                        cd "$workpath"
                      else
                        echo "Не найден файл $isotemppath/$isotempdirname/live/filesystem.squashfs"
                      fi
                    else
                      echo "Не найден каталог $isotemppath/$isotempdirname/live"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno
        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 -type d | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$workpath"
          echo "Обнаружено каталогов: ${#listisotempdirname[*]}"
          if [ ${#listisotempdirname[*]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then
                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[*]}" ]]; then
                  infmsg="Выбран каталог сборки $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno
                  if [[ "$ynaction" = "yes" ]]; then
                    if [[ -d "$isotemppath/$isotempdirname/live/squashfs-root" ]]; then
                      cd "$isotemppath/$isotempdirname/live/"
                      mksquashfs "$isotemppath/$isotempdirname/live/squashfs-root" "$isotemppath/$isotempdirname/live/filesystem.squashfs" -b 1024k -comp xz -Xbcj x86 -e boot
                      cd "$workpath"
                    else
                      echo "Не найден каталог $isotemppath/$isotempdirname/live/squashfs-root"
                    fi
                    echo ""
                    break 2
                  fi
                fi
              fi
            done
          fi
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which fly-fm 2>/dev/null)" ]]; then
          fly-fm
        else
          echo "fly-fm не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which doublecmd 2>/dev/null)" ]]; then
          $(doublecmd) &
        else
          echo "doublecmd не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which fly-admin-repo 2>/dev/null)" ]]; then
          $(fly-admin-repo) &
        else
          echo "fly-admin-repo не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which kgpg 2>/dev/null)" ]]; then
          $(kgpg) &
        else
          echo "kgpg не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        read -p 'Введите команду: ' customcommands
        $(eval "$customcommands") &
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which apt 2>/dev/null)" ]]; then
          apt update
          apt install -y isolinux
        else
          echo "apt не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which apt 2>/dev/null)" ]]; then
          apt update
          apt install -y xorriso
        else
          echo "apt не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        if [[ -n "$(which apt 2>/dev/null)" ]]; then
          apt update
          apt install -y grub-pc-bin squashfs-tools
        else
          echo "apt не обнаружен"
        fi
        echo ""
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        clear
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        kill -9 $$
      fi
      break
    done
  done
}

if [ "$(id -u)" -eq 0 ]; then
  main
else
  echo "Требуются права root для выполнения скрипта"

  sudo -k --prompt="Введите пароль для повышения прав: " "$0"

  if [[ "$(ps --no-header --pid $PPID | rev | cut -d ' ' -f 1 | rev)" != "bash" ]]; then
  kill -9 $PPID
  fi
fi
