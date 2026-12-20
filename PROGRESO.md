# Progreso: Epson QX-10 para la familia MiST

Organización: rwmist-devel. Origen: teiram/calypso-ports (commit 10a7fa0, 19/12/2026),
qx10 v0.3; submódulos T80@f7f776b (teiram), t48@f77d2f9 (freecores), mist-modules@d239442.

## Hecho
- Estructura del repo (como Altair8800_MiST). Top de placa con macros.
- PLL: desde 27 MHz no salen 32/64/25,26 a la vez ("Can't implement PLL"): vídeo a 25,04
  (27·64/69); desde 50 MHz exacto (48/95). mkboards.py admite 'ratio50|ratio27'.
- rtl/memory.sv: captura en bajada (dq_n) y registro en subida, sin ciclos extra. Una
  primera versión añadía un ciclo por un error del modelo de SDRAM del banco de pruebas
  (sacaba el dato un ciclo tarde); corregido el modelo (CL2: dato tAC tras el 1.er flanco,
  retardos de pines 3/1 ns), el original pasa con reloj normal y esta versión con el
  invertido; la del ciclo extra falla. Refresco 480 (8192 filas a 64 MHz).
- 20/12: compilan las cuatro placas y cumplen tiempos (recompilado tras la corrección). SiDi 70 % LE, MiST 64 %, ~15,5k LE.
  RBF en releases/ (Quartus 17.0.2; MiST con 13.1.4).

- 20/12: HDMI en SiDi128 (IT6613, lo configura el ARM por I2C; FEATURES bit 14; i2c_master en
  el reloj de user_io). rtl/hdmi_sidi128.sv: segundo mist_video siempre a 31 kHz con
  VIDEO_CLEANER, HDMI_PCLK = reloj de vídeo invertido por DDIO, HDMI_RST fijo a 1, audio I2S
  copiado a los pines HDMI. hdmi_wait: reset de 2,5 s solo al encender. Reloj HDMI: 25,04 MHz (clk_vid), sin doblar. La temporización de rtl/video.sv no tiene reset.

## Pendiente
- Pruebas en placa.
