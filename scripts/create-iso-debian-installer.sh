#!/bin/bash

shopt -s dotglob
IFS=$'\n'

check_path='^[A-Za-zА-Яа-я0-9(),./@_[:space:]-]+$'

if ! [[ "$(realpath "$0")" =~ $check_path ]]; then
  echo -e "\nПуть к запускаемому скрипту содержит запрещенные символы."
  exit 1
else
  #Запись пути к каталогу в переменную (каталог с файлом скрипта)
  dir_runscript="$(dirname "$(realpath "$0")")"
fi

cd "$dir_runscript"

checknum='^[0-9]+$'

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

  isotemppath="$dir_runscript/iso-temp"
  isooutpath="$dir_runscript/iso-out"
  repopath="$dir_runscript/repo"

  listworkdir=("$isotemppath" "$isooutpath" "$repopath")

  for ((i = 0; i < ${#listworkdir[@]}; i++)); do

    if ! [[ -d "${listworkdir[i]}" ]]; then

      mkdir -p "${listworkdir[i]}" && chown root:root -c "${listworkdir[i]}" && chmod 777 "${listworkdir[i]}"

      if [[ "$?" -eq "0" ]]; then
        echo "Создан каталог: '${listworkdir[i]}'"
        echo ""
      else
        echo ""
        echo "Не удалось создать каталог '${listworkdir[i]}'"
        exit 1
      fi
    fi
  done

  while true; do
    echo -e "\n-----Скрипт с командами для сборки debian installer-----\n"

    echo "Путь к каталогам сборки (может содержать символьные ссылки на каталоги сборки): '$isotemppath'"
    echo ""
    echo "Путь к каталогу готовых iso: '$isooutpath'"
    echo ""
    echo "Путь к каталогам репозиториев (может содержать символьные ссылки на каталоги репозиториев): '$repopath'"
    echo "--------------------------------------------------------"

    COLUMNS=1
    select actions in "Скопировать репозиторий в каталог сборки" "Распаковать initrd console" "Запаковать initrd console" "Распаковать initrd gtk" "Запаковать initrd gtk" "Собрать iso" "Установить xorriso и isolinux" "Очистить экран" "Выход"; do

      echo ""
      let num=1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno

        if [[ "$ynaction" = "yes" ]]; then
          cd "$repopath"

          readarray -d ';' -t listreponame < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$dir_runscript"
          echo "Обнаружено каталогов репозиториев: ${#listreponame[@]}"

          [[ "${#listreponame[@]}" -eq "0" ]] && break

          echo -e "\nВыберите репозиторий\n"

          select reponame in "${listreponame[@]}"; do

            if [[ "$REPLY" =~ $checknum ]]; then

              if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listreponame[@]}" ]]; then
                infmsg="Выбран репозиторий: $reponame. Продолжить? [y/n]: "
                errmsg="Возврат в главное меню"
                yesorno

                if [[ "$ynaction" = "yes" ]]; then

                  if [[ -d "$repopath/$reponame/dists" && -d "$repopath/$reponame/pool" ]]; then
                    echo ""
                    break
                  else
                    echo -e "\nВ выбранном каталоге не обнаружен каталог dists или pool. Возврат в главное меню.\n"
                    break 2
                  fi
                else
                  break 2
                fi
              fi
            fi
          done

          cd "$isotemppath"
          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')
          cd "$dir_runscript"
          echo "Обнаружено каталогов сборки: ${#listisotempdirname[@]}"

          [[ "${#listisotempdirname[@]}" -eq "0" ]] && break

          select isotempdirname in "${listisotempdirname[@]}"; do

            if [[ "$REPLY" =~ $checknum ]]; then

              if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                errmsg="Возврат в главное меню"
                yesorno

                if [[ "$ynaction" = "yes" ]]; then
                  echo -e "\nУдаление каталогов dists и pool в каталоге сборки\n"

                  rm -f -R "$isotemppath/$isotempdirname/dists"
                  rm -f -R "$isotemppath/$isotempdirname/pool"

                  echo -e "\nКопирование репозитория в каталог сборки\n"
                  cp -R -f -v "$repopath/$reponame/dists" "$isotemppath/$isotempdirname"
                  cp -R -f -v "$repopath/$reponame/pool" "$isotemppath/$isotempdirname"

                  echo -e "\nСоздание файла md5 хеш-сумм репозитория\n"

                  cd "$isotemppath/$isotempdirname/"
                  find ./dists/ -type f -exec md5sum "{}" + >"$isotemppath/$isotempdirname/md5sum.txt"
                  find ./pool/ -type f -exec md5sum "{}" + >>"$isotemppath/$isotempdirname/md5sum.txt"
                  echo ""

                  temp_name_repo="$(find "$isotemppath/$isotempdirname/dists/" -maxdepth 1 -type d 2>/dev/null | head -n +2 | tail -n 1)"

                  if [[ -n "$temp_name_repo" ]]; then
                    echo -e "\nСоздание симлинка stable\n"
                    ln -sf "$temp_name_repo" "$isotemppath/$isotempdirname/dists/stable"
                    echo ""
                  fi

                  cd "$dir_runscript"

                  break 2
                else
                  break 2
                fi
              fi
            fi
          done
        else
          break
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

          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd "$dir_runscript"

          echo "Обнаружено каталогов сборки: ${#listisotempdirname[@]}"

          if [ ${#listisotempdirname[@]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                  infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Возврат в главное меню"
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
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno

        if [[ "$ynaction" = "yes" ]]; then
          cd "$isotemppath"

          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd "$dir_runscript"

          echo "Обнаружено каталогов сборки: ${#listisotempdirname[@]}"

          if [ ${#listisotempdirname[@]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                  infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Возврат в главное меню"
                  yesorno

                  if [[ "$ynaction" = "yes" ]]; then

                    if [[ -d "$isotemppath/$isotempdirname/install.amd/initrd-extract" ]]; then

                      rm -f -v "$isotemppath/$isotempdirname/install.amd/initrd"
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/initrd.gz"

                      cd "$isotemppath/$isotempdirname/install.amd/initrd-extract"

                      find . | cpio -o -H newc >"$isotemppath/$isotempdirname/install.amd/initrd"
                      gzip "$isotemppath/$isotempdirname/install.amd/initrd"

                      cd "$dir_runscript"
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

          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd "$dir_runscript"

          echo "Обнаружено каталогов сборки: ${#listisotempdirname[@]}"

          if [ ${#listisotempdirname[@]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                  infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Возврат в главное меню"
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

          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd "$dir_runscript"

          echo "Обнаружено каталогов сборки: ${#listisotempdirname[@]}"

          if [ ${#listisotempdirname[@]} -gt "0" ]; then
            select isotempdirname in "${listisotempdirname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                  infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                  errmsg="Возврат в главное меню"
                  yesorno

                  if [[ "$ynaction" = "yes" ]]; then

                    if [[ -d "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract" ]]; then

                      rm -f -v "$isotemppath/$isotempdirname/install.amd/gtk/initrd"
                      rm -f -v "$isotemppath/$isotempdirname/install.amd/gtk/initrd.gz"

                      cd "$isotemppath/$isotempdirname/install.amd/gtk/initrd-extract"

                      find . | cpio -o -H newc >"$isotemppath/$isotempdirname/install.amd/gtk/initrd"
                      gzip "$isotemppath/$isotempdirname/install.amd/gtk/initrd"

                      cd "$dir_runscript"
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
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno

        if [[ "$ynaction" = "yes" ]]; then

          if [[ -z "$(which xorriso 2>/dev/null)" ]] || ! [[ -f "/usr/lib/ISOLINUX/isohdpfx.bin" ]]; then

            echo "Не найден исполняемый файл xorriso или файл /usr/lib/ISOLINUX/isohdpfx.bin. Установите необходимые пакеты xorriso и isolinux. Статус:
    xorriso - $([ -n "$(which xorriso 2>/dev/null)" ] && echo "Найден" || echo "Не найден")
    /usr/lib/ISOLINUX/isohdpfx.bin - $([ -f "/usr/lib/ISOLINUX/isohdpfx.bin" ] && echo "Найден" || echo "Не найден")"

            break
          fi

          cd "$isotemppath"

          readarray -d ';' -t listisotempdirname < <(find ./ -maxdepth 1 \( -type d -o -type l \) | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd "$dir_runscript"

          echo "Обнаружено каталогов: ${#listisotempdirname[@]}"

          [[ ${#listisotempdirname[@]} -eq "0" ]] && break

          select isotempdirname in "${listisotempdirname[@]}"; do

            if [[ "$REPLY" =~ $checknum ]]; then

              if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listisotempdirname[@]}" ]]; then
                infmsg="Выбран каталог сборки: $isotempdirname. Продолжить? [y/n]: "
                errmsg="Возврат в главное меню"
                yesorno

                if [[ "$ynaction" = "yes" ]]; then

                  cd "$isotemppath/$isotempdirname/"

                  temp_name_iso="$(date +"%Y%m%d-%H%M%S-%3N")"

                  xorriso -as mkisofs -o "$isooutpath/installer-custom-di_$temp_name_iso.iso" -volid "inst-di_$temp_name_iso" -R -r -joliet -joliet-long -partition_cyl_align "off" -iso-level 4 -full-iso9660-filenames -isohybrid-mbr /usr/lib/ISOLINUX/isohdpfx.bin -c isolinux/boot.cat -b isolinux/isolinux.bin -no-emul-boot -boot-load-size 4 -boot-info-table -eltorito-alt-boot -e boot/grub/efi.img -no-emul-boot -isohybrid-gpt-basdat "./"

                  cd "$dir_runscript"

                  echo ""
                  break 2
                else
                  break 2
                fi
              fi
            fi
          done
        fi
      fi

      let num=$num+1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno

        if [[ "$ynaction" = "yes" ]]; then

          if [[ -n "$(which apt 2>/dev/null)" ]]; then
            apt update && apt install -y xorriso isolinux
          else
            echo "apt не обнаружен"
          fi

          echo ""
          break
        fi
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

if [[ "$(id -u)" -eq 0 ]]; then
  main
else
  echo "Требуются права root для выполнения скрипта"

  sudo -k --prompt="Введите пароль для повышения прав: " "$0"

  if [[ "$(ps --no-header --pid $PPID | rev | cut -d ' ' -f 1 | rev)" != "bash" ]]; then
    kill -9 $PPID
  fi
fi
