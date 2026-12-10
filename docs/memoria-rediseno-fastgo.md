# Memoria · Rediseño FastGo (para guardar en Engram)

Proyecto: flutter_app (FastGo), app de delivery multi-categoría para Tingo María, Perú. Moneda S/.
Fecha de la sesión: 2026-09-27. Lienzo de diseño: "FastGo — Rediseño" (Claude, tipo Design).

## Decisiones tomadas por el usuario
- No quiere un diseño "tipo Rappi" ni genérico. Nada que se vea "hecho con IA".
- No quiere íconos genéricos (Material). Sí acepta imágenes reales.
- El login (welcome_screen.dart) se queda EXACTAMENTE como el original: degradado #EC5B13 → #9A3412 → #221610, puntos, círculos suaves, botones Google (blanco), celular (#25D366), correo (#334155), "Otros métodos". Solo se corrige "Tingo Maria" → "Tingo María".
- Dirección elegida para el resto: "Noche · Original A" (oscuro, cálido), luego pedida en versión MATE: sin brillos, sin degradados llamativos, sin glow, sin marcas de agua.
- El menú inferior con 5 palabras (Inicio, Pedidos, Ofertas, Carrito, Perfil) le pareció horrible. Versión vigente: "Inicio · Pedidos · Cuenta" en texto + botón fijo de carrito con cantidad y total ("4 · S/ 58.90"). Ofertas pasa a sección de Inicio.
- Rechazó las ilustraciones tipo emoji (Noto) como imágenes: exige FOTOS REALES editadas (mismo tono, recorte y grano).
- Quiere animaciones con assets reales (SVG/Lottie), no dibujadas por la IA. En Seguimiento y Pedidos especialmente.
- Pide calidad de "frontend senior avanzado" y "0 errores visuales".

## Sistema visual vigente (Noche mate)
- Fondo #16100D · superficie #201814 · elevada #2A201B · líneas #2C221C / #3A2E27
- Texto #F2EAE2 · secundario #B3A59A · terciario #8E8076
- Acento terracota: relleno #BF4E20 (texto #FFF6EE), texto/enlaces #E07A4A
- Descuento: mostaza #D8A93B (texto #16100D). Entregado #8FBF97. Cancelado #E09A8C
- Tipografía: títulos/montos "Bricolage Grotesque" 600–700; texto "Onest" 400–600
- Firma de marca: esquina cortada en diagonal (como la F del logo), solo en promo y oferta destacada
- Logo: F naranja geométrica (assets/icon/icon.png)

## Problemas encontrados en el código (pendientes)
- main.dart define tema oscuro pero las pantallas pintan fondo claro a mano (centralizar en AppTheme).
- Datos falsos: "CLIENTE PREMIUM", "2,450 puntos", "Nivel Oro", "Versión 4.2.0" (pubspec 1.0.0), hora "12:30 PM" y placa "ABC-1234" fijas en seguimiento, "El restaurante está cocinando" para cualquier tienda, banner "Hasta 50 %".
- Botones sin acción: buscador de Inicio, "Ver todos", campana, filtro de Ofertas, Métodos de pago, Seguridad, Centro de ayuda.
- Si la API falla, Inicio muestra productos demo como reales.
- Envío "Gratis" fijo en carrito y checkout.
- assets/icon/icon.png tiene el patrón de cuadritos PINTADO (no es transparencia real).
- Contraste: blanco sobre #EC5B13 = 3.4:1 (no pasa AA en texto normal).

## Bloqueo de la sesión
La sesión de Claude (Cowork, nube) tenía internet bloqueado para Unsplash, Pexels, npm, googleusercontent. Por eso no pudo bajar fotos reales. Siguiente paso: hacerlo en una sesión con internet (Claude Code en la Mac) usando el prompt de abajo.

## Prompt para continuar
Ver docs/prompt-rediseno-fastgo.md
