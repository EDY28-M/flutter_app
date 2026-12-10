# Prompt · Rediseño FastGo con fotos reales y animaciones

Actúa como diseñador de producto senior y desarrollador frontend Flutter avanzado. Trabajas sobre mi app de delivery "FastGo" (Flutter, carpeta actual). Es una app multi-categoría para Tingo María, Perú: restaurantes, comida rápida, cafetería, farmacia, bodega/tienda, licorería, mascotas, tecnología, ferretería, boutique. Moneda: soles (S/).

## OBJETIVO
Rediseñar TODA la app para que se vea profesional, con fotografía real editada y animaciones de calidad, sin verse genérica ni "hecha con IA". Luego implementarla en Flutter con 0 errores visuales.

## 1. LEE EL PROYECTO PRIMERO
- Revisa lib/ completo: screens, widgets, providers, services, core/app_theme.dart, core/app_colors.dart, utils/order_status.dart.
- Usa solo campos que existen en la API (name, image_url, price, base_price_amount, offer_price_amount, is_on_offer, store_name, avg_rating, prep_time_min, order_code, status, eta_minutes, rider, items, total, etc.). No inventes datos en la app real.
- Lee docs/memoria-rediseno-fastgo.md: ahí están las decisiones ya tomadas.

## 2. NO TOCAR EL LOGIN
welcome_screen.dart se queda con su diseño actual: degradado #EC5B13 → #9A3412 → #221610, puntos, botones de Google/celular/correo. Solo corrige "Tingo Maria" → "Tingo María" y sube el texto legal de opacidad 0.4 a 0.6.

## 3. DIRECCIÓN VISUAL (el resto de pantallas)
Estilo "Noche mate": oscuro, cálido, sin brillos, sin degradados llamativos, sin glow, sin emojis, sin íconos genéricos de Material.
Paleta:
- Fondo #16100D · superficie #201814 · superficie elevada #2A201B · líneas #2C221C / #3A2E27
- Texto #F2EAE2 · secundario #B3A59A · terciario #8E8076
- Acento terracota: relleno #BF4E20 con texto #FFF6EE; texto/enlaces #E07A4A
- Descuentos: mostaza #D8A93B con texto #16100D (solo en etiquetas de descuento)
- Estados: entregado #8FBF97 · cancelado #E09A8C
Tipografía (google_fonts): títulos y montos "Bricolage Grotesque" 600–700, letter-spacing −0.02 a −0.03 em. Texto "Onest" 400–600.
Forma: radios de 12–18 px. Firma de marca: esquina cortada en diagonal (como la F del logo), solo en la promo principal y en la oferta destacada.
Todo contraste debe cumplir WCAG AA (4.5:1 texto normal). Botones y zonas táctiles de mínimo 44×44.

## 4. FOTOGRAFÍA REAL (obligatorio)
Busca en Unsplash o Pexels (licencia libre para uso comercial; guarda autor y URL en assets/photos/CREDITOS.md) fotos reales para:
hamburguesa, pizza, papas fritas, limonada, alitas BBQ, café pasado, croissant, pollo a la brasa, caja de paracetamol o blíster, alcohol en gel, saco de arroz, pan, comida para perro, cerveza, fachada de restaurante de noche, fachada de farmacia, repartidor en moto (Latinoamérica si es posible).
Criterios: comida fotografiada de cerca, fondo oscuro o neutro, luz lateral cálida, sin texto ni marcas visibles, sin personas mirando a cámara.
Edición (Python + Pillow u otra herramienta local), igual para TODAS para que parezcan una sola sesión de fotos:
- Recorte: 4:3 para tarjetas, 1:1 para miniaturas, 16:9 para portadas; sujeto centrado ocupando ~70 %.
- Color: temperatura cálida (+6 a +10), saturación −8 a −12 %, negros levantados levemente (efecto mate), contraste medio, viñeta suave (10–15 %) y grano fino (2–3 %).
- Exporta en WebP calidad 82, máximo 1200 px de lado, a assets/photos/ con nombres claros (burger_4x3.webp, etc.).
- Muéstrame un antes/después de 3 fotos antes de procesar el resto.

## 5. ANIMACIONES (con assets reales, no dibujadas a mano)
- Seguimiento: mapa real con flutter_map y teselas oscuras de CARTO "dark_matter" (atribución a OSM/CARTO). Ruta tienda → cliente como polyline terracota que se va dibujando, marcador del repartidor que avanza suavemente por la ruta y pulso en el destino. Usa la foto real del repartidor en su tarjeta.
- Pedidos: tarjeta del pedido en curso con una pequeña animación Lottie de repartidor (LottieFiles, licencia libre, paleta ajustada a terracota/crema) y una barra de progreso por etapas según order_status.dart.
- General: entrada escalonada de tarjetas (fade + 12 px hacia arriba, 350 ms, curva easeOutCubic), escala 0.97 al presionar, transición de héroe de la foto del producto entre Tienda y Producto, contador del carrito que rebota al agregar. Todo debe respetar MediaQuery.disableAnimations.

## 6. PANTALLAS A REDISEÑAR
Inicio, Tienda (unir categorías de tienda + catálogo en una sola pantalla con pestañas), Producto (hoja inferior con foto grande, cantidad, "Acompáñala con" y nota para la tienda), Ofertas, Carrito, Confirmar pedido, Seguimiento, Pedidos (en curso, historial y "Pedir de nuevo"), Cuenta, Direcciones, Búsqueda.
Menú inferior: solo texto "Inicio · Pedidos · Cuenta" con una línea terracota bajo la sección activa. A la derecha, un botón fijo del carrito con cantidad y total ("4 · S/ 58.90"). Ofertas pasa a ser sección de Inicio.
La foto es la protagonista en tarjetas y portadas. El texto sobre fotos va siempre con una sombra degradada para que se lea.

## 7. ERRORES QUE YA EXISTEN Y DEBES CORREGIR
- main.dart define un tema oscuro, pero las pantallas pintan fondo claro a mano: centraliza todo en AppTheme con ThemeExtension y elimina colores sueltos.
- Datos falsos en pantalla: "CLIENTE PREMIUM", "2,450 puntos", "Nivel Oro", "Versión 4.2.0" (el pubspec dice 1.0.0), hora "12:30 PM" y placa "ABC-1234" fijas en el seguimiento, "El restaurante está cocinando" para cualquier tipo de tienda, banner "Hasta 50 %". Todo debe salir de la API o eliminarse.
- Botones que no hacen nada: buscador de Inicio, "Ver todos", campana, filtro de Ofertas, "Métodos de pago", "Seguridad", "Centro de ayuda". Conéctalos o quítalos.
- Si la API falla, Inicio muestra productos de demostración como si fueran reales: reemplázalo por un estado de error con botón "Reintentar".
- El envío aparece "Gratis" fijo en carrito y checkout: usa el valor real del backend.
- assets/icon/icon.png tiene el patrón de cuadritos pintado dentro de la imagen (no es transparencia real): genera un ícono limpio y vuelve a correr flutter_launcher_icons.
- Carga de imágenes: usa cached_network_image con placeholder de color de superficie y fade de 200 ms, nunca un spinner dentro de cada tarjeta.

## 8. CRITERIOS DE ACEPTACIÓN ("0 errores visuales")
- Sin desbordes en pantallas de 360×640, 390×844 y 430×932, con escala de texto al 130 % y con nombres de producto y tienda de 60+ caracteres (usa maxLines + ellipsis).
- flutter analyze sin warnings. Agrega golden tests de Inicio, Tienda, Producto, Carrito y Seguimiento.
- Todas las imágenes con semanticLabel. Todos los botones con Semantics y áreas táctiles de 44 px o más.

## 9. FORMA DE TRABAJO
Primero muéstrame las fotos editadas y un mockup de Inicio, Producto y Seguimiento. Cuando los apruebe, implementa pantalla por pantalla, con un commit por pantalla y una línea de qué cambió. No inventes información: si falta un dato del backend, pregúntame.
