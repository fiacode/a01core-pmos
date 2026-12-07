#!/bin/sh
# El boton de la derecha del panel de pmOS es un "directorymenu" (el de por
# defecto de Alpine) que apunta a $HOME: sale vacio. Se cambia por un
# lanzador del Gestor de Ajustes, que es lo que el usuario espera de ese
# boton (y lo que hace pmOS con el resto de botones del dock: terminal,
# archivos, navegador y buscador de apps son "launcher").
#
# El fichero es la plantilla de xfconf que pmOS usa en /etc/xdg/xfce4-phone.
set -e

F=/etc/xdg/xfce4-phone/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml

[ -f "$F" ] || { echo "no existe $F"; exit 0; }

if grep -q 'plugin-17" type="string" value="directorymenu"' "$F"; then
    sed -i 's|<property name="plugin-17" type="string" value="directorymenu"/>|<property name="plugin-17" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce-settings-manager.desktop"/>
      </property>
    </property>|' "$F"
    echo "boton del panel -> lanzador del Gestor de Ajustes"
else
    echo "el boton del panel ya no es un directorymenu"
fi
