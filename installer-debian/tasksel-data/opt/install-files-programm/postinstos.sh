#!/bin/bash

echo "Запущен постинсталляционный скрипт"

#Установка дополнительных пакетов
sh "/opt/install-files-programm/install-extra.sh"

#apt -y reinstall printer-driver-cups-pdf

#Удаление временных пакетов
sh "/opt/install-files-programm/delpkg.sh"

#Удаляем файл ключа репозитория (раскомментируйте и смените название при необходимости) (если tasksel-data переустанавливается на оригинальный, то файл удалится при переустановке)
#rm -f -v "/etc/apt/trusted.gpg.d/astrainstall.asc"

#Установим оригинальный пакет tasksel-data (положите оригинальный пакет, раскомментируйте и смените название при необходимости)
#dpkg -i "/opt/install-files-programm/tasksel-data.deb"

mkdir -p "/etc/apt/trusted.gpg.d"

#Если существует, то удалим каталог (если tasksel-data переустанавливается на оригинальный, то каталога существовать не будет)
if [[ -d "/opt/install-files-programm" ]]; then
rm -f -R -v "/opt/install-files-programm/"
fi
