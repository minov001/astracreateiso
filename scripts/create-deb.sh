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

  debinpath="./Deb-in"
  deboutpath="./Deb-out"
  debtemppath="./Deb-temp"

  listworkdir=("$debinpath" "$deboutpath" "$debtemppath")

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
    COLUMNS=1
    select actions in "Распаковать Deb пакет" "Запаковать Deb пакет" "Распаковать все Deb пакеты" "Запаковать все Deb пакеты" "Очистить экран" "Выход"; do

      echo ""
      let num=1

      if [[ $REPLY = "$num" ]]; then
        echo "Выбранное действие: $actions"
        infmsg="Продолжить? [y/n]: "
        errmsg="Пропуск"
        yesorno

        if [[ "$ynaction" = "yes" ]]; then
          cd "$debinpath"

          readarray -d ';' -t listdebname < <(find ./ -maxdepth 1 -type f | grep -E ".deb$" | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd ..
          echo "Обнаружено файлов *.deb: ${#listdebname[@]}"

          if [[ ${#listdebname[@]} -gt "0" ]]; then
            COLUMNS=1
            select debname in "${listdebname[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listdebname[@]}" ]]; then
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

          cd ..
          echo "Обнаружено каталогов: ${#listdebtemppath[@]}"

          if [[ ${#listdebtemppath[@]} -gt "0" ]]; then
            COLUMNS=1
            select debpath in "${listdebtemppath[@]}"; do

              if [[ "$REPLY" =~ $checknum ]]; then

                if [[ "$REPLY" -gt "0" ]] && [[ "$REPLY" -le "${#listdebtemppath[@]}" ]]; then
                  infmsg="Выбран каталог для сборки пакета $debpath. Продолжить? [y/n]: "
                  errmsg="Пропуск"
                  yesorno

                  if [[ "$ynaction" = "yes" ]]; then
                    namedeb=''

                    while [[ -z "$namedeb" ]]; do
                      read -p 'Введите имя нового пакета (без расширения .deb): ' namedeb
                    done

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
          cd "$debinpath"

          readarray -d ';' -t listdebname < <(find ./ -maxdepth 1 -type f | grep -E ".deb$" | sed -e "s/^..//" | grep -Ev '^$' | sort -u | tr '\n' ';')

          cd ..
          echo "Обнаружено файлов *.deb: ${#listdebname[@]}"

          for ((n = 0; n < ${#listdebname[@]}; n++)); do
            [[ -d "$debtemppath/${listdebname[$n]}" ]] && echo -e "\nУдаление существующего каталога перед распаковкой: '$debtemppath/${listdebname[$n]}'"
            rm -fr "$debtemppath/${listdebname[$n]}"

            echo -e "\nРаспаковка '${listdebname[$n]}'"

            dpkg -x "$debinpath/${listdebname[$n]}" "$debtemppath/${listdebname[$n]}"

            dpkg -e "$debinpath/${listdebname[$n]}" "$debtemppath/${listdebname[$n]}/DEBIAN"
          done
          echo ""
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

          cd ..
          echo "Обнаружено каталогов: ${#listdebtemppath[@]}"

          for ((n = 0; n < ${#listdebtemppath[@]}; n++)); do

            control_file="$debtemppath/${listdebtemppath[$n]}/DEBIAN/control"
            echo -e "\nПроверка каталога '${listdebtemppath[$n]}'"

            if [[ -f "$control_file" ]]; then
              echo -e "\nЗапаковка '${listdebtemppath[$n]}'"

              dpkg -b "$debtemppath/${listdebtemppath[$n]}" "$deboutpath/$(grep -i "^Package:" <"$control_file" | awk '{ print $2}')_$(grep -i "^Version:" <"$control_file" | awk '{ print $2}')_$(grep -i "^Architecture:" <"$control_file" | awk '{ print $2}').deb"
            else
              echo "Не найден файл DEBIAN/control"
            fi
          done
          echo ""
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
