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
  isoinpath="./iso-in"
  isotemppath="$dir_runscript/iso-temp"
  isomountpath="./iso-mount"
  repopath="./repo"

  listworkdir=("$isoinpath" "$isotemppath" "$isomountpath" "$repopath")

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

  echo -e "\nЗапуск проверок. Порядок следующий:
1.Если файлу скрипта передан путь к iso при запуске, то монтирование его в '$isomountpath' и использование в качестве источника копирования, если в нем есть каталоги EFI,dists,pool.

2.Если путь к источнику копирования пуст, то проверка /media/cdrom на наличие каталогов EFI,dists,pool. Если они существуют, т.е подключен диск инсталлятора, то задается вопрос использовать ли /media/cdrom в качестве источника копирования.

3.Если путь к источнику копирования пуст, то создание списка iso файлов в каталоге '$isoinpath' и предложение выбрать файл для монтирования. Если в смонтированном iso есть каталоги EFI,dists,pool, то использовать его в качестве источника копирования.

4.Если путь к источнику копирования пуст и установлен zenity, то предлагается выбрать iso файл для монтирования через диалоговое окно. Если в смонтированном iso есть каталоги EFI,dists,pool, то использовать его в качестве источника копирования."
  installer_dir=""

  echo ""
  read -p "Нажмите Enter для продолжения"
  echo ""

  if [[ -n "$1" ]]; then

    if [[ "$(grep -E '[.]iso$' <<<"$1" | wc -l)" -eq "1" ]]; then

      if [[ -f "$1" ]]; then
        mount "$1" "$isomountpath"

        if [[ "$?" -eq "0" ]]; then

          if [[ -d "$isomountpath/EFI" && -d "$isomountpath/dists" && -d "$isomountpath/pool" ]]; then
            installer_dir="$isomountpath"

            echo -e "\nИсточник копирования: '$isomountpath'"
          else
            echo -e "\nСмонтированный iso не является инсталлятором
Размонитрование iso и переход к следующей проверке."

            umount -l "$isomountpath/"
          fi
        else
          echo -e "\nНе удалось смонитровать iso. Переход к следующей проверке."
        fi
      else
        echo -e "\nУказанный в параметре файл '$1' не найден. Переход к следующей проверке."
      fi
    else
      echo -e "\nУказан путь не к iso файлу. Переход к следующей проверке."
    fi
  else
    echo -e "\nПуть к iso не передан. Переход к следующей проверке."
  fi

  if [[ -z "$installer_dir" ]]; then

    if [[ -d "/media/cdrom/EFI" && -d "/media/cdrom/dists" && -d "/media/cdrom/pool" ]]; then
      infmsg="Обнаружено содержимое инсталлятора в /media/cdrom. Использовать указанный путь в качестве источника для копирования? [y/n]: "
      errmsg="Пропуск. Переход к следующей проверке."
      yesorno

      if [[ "$ynaction" = "yes" ]]; then
        installer_dir="/media/cdrom"

        echo -e "\nИсточник копирования: '$installer_dir'"
      fi
    else
      echo -e "\nВ /media/cdrom не обнаружено необходимого содержимого. Переход к следующей проверке."
    fi
  fi

  if [[ -z "$installer_dir" ]]; then

    list_iso=()
    readarray -d ';' -t list_iso < <(ls -1 "$isoinpath" | grep '[.]iso$' | grep -Ev '^$' | sort -u | tr '\n' ';')

    echo""
    echo "Обнаружено iso файлов в '$isoinpath': ${#list_iso[@]}"
    if [[ ${#list_iso[@]} -gt "0" ]]; then

      infmsg="Выбрать файл для монтирования из '$isoinpath'? [y/n]: "
      errmsg="Пропуск. Переход к следующей проверке."
      yesorno

      if [[ "$ynaction" = "yes" ]]; then
        COLUMNS=1
        PS3="Введите номер: "

        select isoname in "${list_iso[@]}"; do

          if [[ "$REPLY" =~ $checknum ]]; then

            if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#list_iso[@]}" ]]; then
              infmsg="Смонтировать iso '$isoinpath/$isoname'? [y/n]: "
              errmsg="Пропуск. Переход к следующей проверке."
              yesorno
              if [[ "$ynaction" = "yes" ]]; then
                umount -l "$isomountpath/"
                mount "$isoinpath/$isoname" "$isomountpath/"

                if [[ "$?" -eq "0" ]]; then

                  if [[ -d "$isomountpath/EFI" && -d "$isomountpath/dists" && -d "$isomountpath/pool" ]]; then
                    installer_dir="$isomountpath"

                    echo -e "\nИсточник копирования: '$isomountpath'"
                  else
                    echo -e "\nСмонтированный iso не является инсталлятором
Размонитрование iso и переход к следующей проверке."

                    umount -l "$isomountpath/"
                  fi
                else
                  echo -e "\nНе удалось смонитровать iso. Переход к следующей проверке."
                fi
              fi
              echo ""
              break
            fi
          fi
        done
      fi
    else
      echo -e "\nПереход к следующей проверке."
    fi
  fi

  if [[ -z "$installer_dir" ]]; then

    if [[ "$(which "zenity" 2>/dev/null | wc -l)" -eq "1" ]]; then

      infmsg="Выбрать iso файл для монтирования через диалоговое окно zenity? [y/n]: "
      errmsg="Пропуск."
      yesorno

      if [[ "$ynaction" = "yes" ]]; then

        iso_path=""

        while [[ -z "$iso_path" ]]; do
          iso_path="$(zenity --file-selection --file-filter='ISO files (iso) | *.iso' --title="Выберите iso файл" 2>/dev/null)"
        done

        umount -l "$isomountpath/"
        mount "$iso_path" "$isomountpath/"

        if [[ "$?" -eq "0" ]]; then

          if [[ -d "$isomountpath/EFI" && -d "$isomountpath/dists" && -d "$isomountpath/pool" ]]; then
            installer_dir="$isomountpath"

            echo -e "\nИсточник копирования: '$isomountpath'"
          else
            echo -e "\nСмонтированный iso не является инсталлятором
Размонитрование iso."

            umount -l "$isomountpath/"
          fi
        else
          echo -e "\nНе удалось смонитровать iso."
        fi
      fi
    else
      echo -e "\nzenity не установлен. Использование диалогового окна для выбора файла невозможно."
    fi
  fi

  if [[ -z "$installer_dir" ]]; then
    echo -e "\nНет источника копирования."
  else
    infmsg="Хотите ввести имя каталога назначения сами? (в случае отказа, имя каталога, куда будет скопировано содержимое iso, будет сформировано по условию команды скрипта) [y/n]: "
    errmsg="Пропуск."
    yesorno
    if [[ "$ynaction" = "yes" ]]; then

      temp_dir_name=""

      while [[ -z "$temp_dir_name" ]]; do
        read -p 'Введите имя нового каталога: ' temp_dir_name
      done

      dest_dir="$isotemppath/$temp_dir_name"
    else
      if [[ -f "$installer_dir/live/filesystem.squashfs" ]]; then
        dest_dir="$isotemppath/live-installer_$(date +"%Y%m%d-%H%M%S.%3N")"
      else
        dest_dir="$isotemppath/debian-installer_$(date +"%Y%m%d-%H%M%S.%3N")"
      fi
    fi

    mkdir -p "$dest_dir"

    if [[ "$?" -eq "0" ]]; then
      cd "$installer_dir"
      cp -R -v -f * "$dest_dir"

      if [[ "$?" -eq "0" ]]; then
        echo -e "\nДанные успешно скопированы в каталог: '$dest_dir'"
      else
        echo -e "\nОшибка при копировании данных в каталог: '$dest_dir'"
      fi

      cd "$dir_runscript"
    else
      echo -e "\nНе удалось создать каталог: '$dest_dir'"
    fi
  fi

  umount -l "$isomountpath/"
  read -p "Нажмите Enter для завершения"
}

if [[ "$(id -u)" -eq 0 ]]; then
  eval "main$([[ -n "$1" ]] && echo " \"$1\"")"
else
  echo "Требуются права root для выполнения скрипта"

  eval "sudo -k --prompt='Введите пароль для повышения прав: ' \"$0\"$([[ -n "$1" ]] && echo " \"$1\"")"

  if [[ "$(ps --no-header --pid $PPID | rev | cut -d ' ' -f 1 | rev)" != "bash" ]]; then
    kill -9 $PPID
  fi
fi
