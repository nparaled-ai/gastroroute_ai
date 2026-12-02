# Prueba completa de la noche del 01-12-2026 — resumen

Servidor, planificador y emulador levantados (la IP cambió a `192.168.1.17`; en tu `api_client.dart` local queda esa, en GitHub va la `.14`).
Recorrido: registro y login en inglés por pantalla, perfil, moto, ruta con IA de punta a punta, amigos (inglés ↔ alemán), compartir, rodada, resumen, catálogo, avisos, cuenta, textos legales, moderación, y un usuario por idioma (es, en, fr, de, it, pt) por API.
Detalle completo, punto por punto: `HALLAZGOS.md` (esta carpeta).

## Lo que falló y YA ESTÁ ARREGLADO (en `correcciones-noche`, sin subir)

**Graves**
1. **Una ruta compartida con amigos la leía CUALQUIER motero con sesión** (`GET rider/routes/{id}` y `/map`): datos de la ruta, su moto y su origen. Solo se bloqueaban las «privadas». Ahora hay una sola regla (`Route::visibleTo`: dueño, pública, amigo del autor, apuntado o invitado) en las tres pantallas, con prueba automática.
2. **El interruptor «Rutas públicas cerca» se encendía solo al guardar el perfil**: la base decía 0 (apagado) y la app lo leía como activado. Esto deshacía lo que decidimos (avisos apagados por defecto). Medido en el emulador: guardar el perfil pasó el valor de 0 a 1. Arreglado.
3. **31 rutas de la API daban error 500 con un id que no es un número** (rutas, motos, amigos, avisos, moderación, catálogo). Ahora 404, como ya estaban las rodadas.

**Medios**
4. La moto aceptaba HTML en marca, alias y modelo (el resto de textos libres ya lo rechazaban).
5. Los mensajes «No autenticado» y «No autorizado» salían en castellano en todos los idiomas.
6. En alemán, el botón «Alle löschen» de los avisos que añadí se comía el título («Benachrichtigu…»).
7. Detalle de ruta en alemán: la etiqueta «Tú», «Viento 5.03 m/s» y las etiquetas «Apuntado» y «Pendiente» estaban escritas en castellano.
8. Perfil: pulsar Guardar sin nombre no enseñaba nada, porque el aviso sale al final del formulario. Ahora sale también una barra visible.

**Bajos**
9. Nombres internos en los avisos de validación («El campo friend id no existe»). Ahora traducidos en los 6 idiomas.
10. «Motero / Motera» del perfil sin traducir. Ahora sale «Rider», «Biker», «Motard»…
11. «Durchschnittsgeschwindigkeit» partía la tarjeta del resumen en alemán.
12. 4 frases del servidor sin traducir en 5 idiomas («Cuenta inactiva», «Mi salida»…).

## Lo que probé y estaba BIEN
- Registro (aviso de condiciones, idioma guardado, verificación), login, límite de intentos (5 fallos → bloqueo, también para el login bueno), cambiar contraseña (cierra las otras sesiones), eliminar cuenta (sesión y token invalidados).
- Ruta con IA en inglés: sitios de la tabla, «9 rutas restantes» (10 de estreno menos 1), parada de media mañana.
- Amigos: solicitud → «Sent»; aviso a la receptora en alemán con «du»; al aceptar, notificación real al móvil en inglés; compartir, apuntarse; la receptora ve la ruta.
- Rodada: km, logros (3) y perfil a 130 km.
- Accesos cruzados con otra cuenta (borrar, publicar, editar moto, rodada, moderación): todo 404/403. Sin token y con token basura: 401.
- Moderación: denuncia, aviso, oculta, restaura, aviso a la denunciante.
- Textos legales (términos, privacidad, aviso) con tus datos de RANOPLA en es, en, de, fr, pt.
- Catálogo y fichas en alemán: «Geprüft am 13. November 2026», «22,9 km».

## Lo que NO he arreglado y te pregunto (ninguno es grave)
1. **La parada de media mañana sigue nombrando «Bar El Rincón · 0 reviews»**, un local que no es partner. Es lo del 3.1 (paradas de comer solo con partners), que dejaste pendiente.
2. **La numeración de las paradas salta del 3 al 5**: la parada de comer se lleva el número 4 sin decirlo. ¿Que la parada de comer no consuma número (1, 2, 3, comida, 4)?
3. **«Buscar moteros» sigue diciendo «Sent» tras aceptarte la amistad**, hasta que recargas la pantalla. ¿Lo refresco al volver a la pantalla?
4. **«Usar mi ubicación» sin GPS no da ninguna respuesta visible** dentro de la hoja del punto de salida (en el plan del catálogo sí avisa). ¿Pongo la barra de aviso también ahí?
5. **Prueba que quedó a medias:** teclear a mano con la herramienta del emulador pierde letras, así que formularios largos (nombre, apellidos) los rellené por API. La pantalla de crear moto la vi pero no la rellené a mano.

## Estado
- Servidor: 21 pruebas automáticas, todas pasan. App: 35 pruebas, análisis sin avisos.
- Dos commits nuevos en `correcciones-noche` de cada repo (servidor `716ed1f`, app `b58f4b2`), SIN subir. Dime «fusiónalo y súbelo» cuando los quieras.
- Datos de prueba de la noche borrados (rutas, rodadas, amistades, denuncias, motos). Quedan las cuentas `noche2a`, `noche2b`, `noche2es/fr/it/pt` (clave `Noche2026xyz`); dime si las borro.
