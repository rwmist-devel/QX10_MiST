# Epson QX-10 para MiST, SiDi, SiDi128 y Poseidon

[English version](README.md)

El Epson QX-10 de 1983, con 256 KB de RAM, 128 KB de memoria de vídeo (µPD7220, 640x400),
la placa monocroma, dos disqueteras y la tarjeta MultiFont, para las placas de la familia
MiST.

Es el core para Calypso de Manuel Teira
([teiram/calypso-ports](https://github.com/teiram/calypso-ports/tree/master/qx10),
versión 0.3).

| | Poseidon | SiDi128 | MiST | SiDi |
|---|---|---|---|---|
| FPGA | EP4CGX150 | 10CL120 | EP3C25 | EP4CE22 |
| Vídeo | VGA 6 bits | VGA 8 bits | VGA 6 bits | VGA 6 bits |
| Reloj de píxel | 25,26 MHz | 25,26 MHz | 25,04 MHz | 25,04 MHz |
| Audio | I2S | I2S | sigma-delta | sigma-delta |
| HDMI | – | sí, con sonido | – | – |

El vídeo es de 31 kHz, directo a la salida VGA.

## HDMI (SiDi128)

En la SiDi128 el core también saca vídeo y sonido por el conector HDMI (transmisor
ITE IT6613). Imagen: la misma imagen de 640x400 a 70 Hz, con su reloj de punto de 25,04 MHz; su temporización no se para nunca.

- El ARM de la placa configura el transmisor por I2C 1 o 2 s después de cargar el core.
  El core espera en reset 2,5 s al encender (no tras el reset del OSD), para que su
  primera pantalla se vea en la tele.
- La salida HDMI tiene su propia cadena de vídeo (`rtl/hdmi_sidi128.sv`): siempre es de
  31 kHz, sea cual sea la opción 15/31 kHz de la salida VGA, su reloj de píxel es una
  salida fija de la PLL y la temporización del core sigue funcionando durante los
  resets, así que la tele no pierde el sincronismo al hacer reset ni al cambiar el OSD.
  La FPGA nunca resetea el transmisor, porque se perdería la configuración del ARM.

## Estado

Compila y cumple tiempos en las cuatro placas. Falta probarlo en las placas: se agradecen
los informes.

## Uso

Los caracteres de la tarjeta MultiFont van en `QX10.ROM` en la raíz de la SD (está en
`releases/`). También se pueden cargar con *Load ROM*. El fichero tiene las seis ROM de la
tarjeta, de 16 KB cada una, en este orden: 1A, 2A, 1B, 2B, 3A y 3B. Sin él el ordenador
funciona, pero sin la tarjeta.

El ordenador arranca desde el disco de la unidad A: elige una imagen con *Drive A* y
arranca. Sin disco muestra `INSERT DISKETTE`.

Elige con *Keyboard* el teclado que espera el sistema del disco. La mayoría de los discos
americanos, entre ellos Valdocs y TPM, usan HASCI, y los europeos ASCII. CP/M dice cuál
tiene activado en su primera pantalla.

Los caracteres son los del ordenador europeo. Los programas americanos dibujan los marcos
con otros, y TPM llena la pantalla de `>` al borrarla. *Load Font* carga la ROM americana,
`qga.2e`, con la extensión ROM o BIN.

### Discos

Imágenes EDSK, con la extensión DSK. Los programas pueden escribir en ellas, pero no
formatearlas. `tools/imd2edsk.py` y `tools/td02edsk.py` convierten ficheros de ImageDisk y
TeleDisk.

### Tarjeta MultiFont

La usa el CP/M MultiFonts europeo. Su orden `MFONT` muestra el texto con los caracteres de
la tarjeta, y `NORM` vuelve a los normales. MFBASIC también puede escribir con todos sus
tipos de letra.

`MATRIX.DSK` (en `releases/`) arranca CP/M y tiene un programa para la tarjeta, `MATRIX`:
las teclas del 1 al 9 cambian su velocidad, S el tamaño de las letras, y cualquier otra lo
termina. Necesita el teclado HASCI.

## Teclado

Las letras, los números y el teclado numérico están en su sitio. Las demás teclas son:

| Tecla | ASCII | HASCI |
|---|---|---|
| Esc | ESC | STOP |
| F1 a F10 | F1 a F10 | HELP, COPY DISK, UNDO, STORE, RETRIEVE, PRINT, INDEX, MAIL, MENU, CALC |
| F11 | MF1 | SCHED |
| Bloq Despl | BREAK | DRAW |
| Bloq Num | PAUSE | |
| Impr Pant | SCRN DUMP | DEC TAB |
| Insert | INS | INSERT |
| Supr | DEL | borra a la derecha |
| Inicio | HOME | BOLD |
| Fin | CLS | ITALIC |
| Re Pág | HELP | STYLE |
| Av Pág | LF | SIZE |
| Bloq Mayús | CAPS LOCK | SHIFT LOCK |
| Alt | GRPH SHIFT | GRPH SHIFT |
| ' (teclado de EE. UU.) | : y * | ' y " |
| = (teclado de EE. UU.) | ^ y ~ | = y + |
| ` (teclado de EE. UU.) | @ | ^ |

En el teclado ASCII los símbolos con Shift son los del original: " es Shift y 2, e = es
Shift y -.

## OSD

| Opción | Notas |
|---|---|
| Drive A, Drive B | imágenes de disco (`.DSK`) |
| Keyboard | ASCII o HASCI |
| Load ROM | los caracteres de la tarjeta MultiFont; reinicia el ordenador |
| Load Font | cambia los caracteres por los de un fichero ROM de 4 KB |
| MultiFont Card | pone o quita la tarjeta; usa *Reset* después de cambiarlo |
| Screen | color del monitor: verde, blanco o ámbar |
| Persistence | los puntos brillan un momento al apagarse, como en el monitor original |
| Reset | |

El LED se enciende mientras se carga un fichero, gira un motor o se usa un disco.
`QX10.info` (en `releases/`) es el fichero de información para el firmware.

## Cambios respecto al core de Calypso

- Salida HDMI en la SiDi128 (`rtl/hdmi_sidi128.sv`, ver arriba).
- Top de placa (`rtl/qx10_mist_top.sv`) para las cuatro placas, elegidas con una macro en
  cada `.qsf`: reloj de 27 o 50 MHz, VGA de 6 u 8 bits, audio I2S o sigma-delta. Desde
  27 MHz un PLL no puede dar a la vez 32, 64 y 25,26 MHz, así que el reloj de píxel es de
  25,04 MHz en MiST y SiDi (un 0,9 % más lento, la imagen es la misma).
- SDRAM (`rtl/memory.sv`): `SDRAM_CLK` es el reloj de memoria invertido en el registro DDIO
  del pin. El chip ve las órdenes medio ciclo después de que salen y su dato llega medio
  ciclo antes, así que el dato se toma en el flanco de bajada y se registra en el siguiente
  de subida, donde el core de Calypso tomaba los pines. Refresco para chips de 8192 filas.
- `sim/run.sh`: banco de pruebas del controlador (Icarus Verilog) con un modelo del chip
  (latencia CAS 2, retardos de los pines): la CPU y el GDC escriben y leen, y el vídeo lee
  ráfagas de 8 palabras, todo comparado con una copia de la memoria.
- Escritura segura en la SD (`rtl/user_io_sd.v`): ninguna escritura va a una unidad sin imagen, y si cambias el disco
  mientras se está grabando, el resto no va al nuevo. La orden termina con error, pero el
  programa puede seguir con otras: mejor no cambiar el disco mientras trabaja.
- `rtl/u765.sv`: montar un disco mientras trabaja la otra unidad ya no da errores en ella.

## Compilar

```
git clone --recursive https://github.com/rwmist-devel/QX10_MiST.git
```

Cada placa tiene su proyecto en `boards/<placa>/` (`qx10_<placa>.qpf`):

- Poseidon, SiDi128, SiDi: Quartus Prime Lite 17.0.
- MiST: Quartus II 13.1 (el último con Cyclone III).

Los PLL (`pll.v` de cada placa: 32 MHz para el core, 64 MHz para la SDRAM y el reloj de
píxel) y los `.qsf` los genera `tools/mkboards.py`. Las restricciones de tiempos son
comunes a todas las placas (`boards/qx10.sdc`).

GitHub Actions (`.github/workflows/build.yml`) compila las cuatro placas y guarda los
`.rbf` como artefacto; una etiqueta `v*` crea además una release.

## Créditos

- **Manuel Teira (teiram)**: el core Epson QX-10, la tarjeta MultiFont y las herramientas.
- **Gyorgy Szombathelyi**: el µPD765 (`rtl/u765.sv`).
- **Daniel Wallner y otros**: el T80. **Arnim Läuger**: el T48 (el MCS-48 de la tarjeta
  MultiFont).
- **mist-devel**: mist-modules y el firmware de MiST.

## Agradecimientos

- Al **[Retro-Wiki](https://www.retrowiki.es) FPGA-dev Team**.
- A **Ron (RetroCripta)**, por sus ideas y por probar las versiones.

## Ayuda de IA y recursos

Partes de este port se han desarrollado con la ayuda de Claude (Anthropic): código,
simulación y documentación. El acceso lo ha proporcionado
[Advanced Computer Trading, S.L.](https://www.actsl.com), que ha autorizado su publicación.
Las decisiones de diseño, la integración, las pruebas en hardware y la revisión final son
del autor.

## Licencia

Este programa es software libre: puedes redistribuirlo y/o modificarlo bajo los términos de
la Licencia Pública General GNU publicada por la Free Software Foundation, en su versión 3 o
(a tu elección) cualquier versión posterior. Ver [LICENSE](LICENSE).

Hace falta la versión 3 porque los ficheros de mist-modules son GPL v3 o posterior. El top
del core de Calypso y el µPD765 son GPL v2 o posterior; los demás ficheros del core no
llevan aviso (calypso-ports no tiene fichero LICENSE), y los de terceros mantienen sus
propios avisos. Las ROM del QX-10 pertenecen a sus dueños.

## Exención de responsabilidad

Este proyecto se ofrece "tal cual", sin garantía de ningún tipo. Los autores no serán
responsables de ningún daño derivado de su uso; úsalo bajo tu propia responsabilidad.

---

Port de Shaeon (Carlos Palmero).
