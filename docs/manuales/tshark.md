# 04. Manual de usuario de TShark
## Captura, inspección y análisis de tráfico de red desde la línea de comandos

**Nivel:** Inicial a avanzado  
**Plataforma principal:** GNU/Linux  
**Herramienta:** TShark (Wireshark CLI)  
**Formato de capturas:** PCAP / PCAPNG

---

# Índice

1. Introducción a TShark
2. Conceptos fundamentales de redes y captura
3. Instalación y configuración
4. Primeros pasos
5. Anatomía de un comando TShark
6. Captura de tráfico en tiempo real
7. Filtros de captura
8. Filtros de visualización
9. Lectura y análisis de archivos PCAP
10. Interpretación de paquetes y protocolos
11. Análisis de protocolos habituales
12. Estadísticas y análisis de conversaciones
13. Exportación de datos
14. Diagnóstico de problemas de red
15. Análisis de seguridad
16. Automatización y scripting
17. Capturas remotas
18. Optimización y buenas prácticas
19. Casos prácticos completos
20. Ejercicios de aprendizaje
21. Referencia rápida de comandos
22. Glosario
23. Recursos oficiales

---

# 1. Introducción a TShark

## 1.1. ¿Qué es TShark?

TShark es un analizador de protocolos de red que permite capturar, inspeccionar, decodificar y analizar paquetes de red desde una terminal.

Forma parte del proyecto Wireshark y utiliza el mismo motor de análisis de protocolos.

Su principal diferencia respecto de Wireshark es la interfaz:

- **Wireshark:** entorno gráfico para inspeccionar visualmente el tráfico.
- **TShark:** interfaz de línea de comandos para realizar las mismas tareas mediante instrucciones.

TShark permite trabajar tanto con tráfico en tiempo real como con archivos de capturas previamente almacenados.

Es especialmente útil para:

- Administradores de sistemas.
- Ingenieros de redes.
- Técnicos de infraestructura.
- Analistas de seguridad.
- Especialistas en troubleshooting.
- Automatización y monitoreo.
- Investigación de incidentes.

## 1.2. ¿Para qué sirve?

Imaginemos que una computadora no puede conectarse a un servidor.

El problema podría estar en:

- La resolución DNS.
- La puerta de enlace.
- El enrutamiento.
- Un firewall.
- El establecimiento de una conexión TCP.
- El propio servidor.
- Una aplicación que no responde.

TShark permite observar los paquetes que circulan por la red y reconstruir lo que está sucediendo.

Por ejemplo:

```bash
tshark -i eth0
```

Este comando comienza a capturar tráfico desde la interfaz `eth0` y muestra un resumen de cada paquete recibido.

## 1.3. TShark frente a Wireshark y tcpdump

| Característica | TShark | Wireshark | tcpdump |
|---|---|---|---|
| Interfaz | CLI | Gráfica | CLI |
| Captura en vivo | Sí | Sí | Sí |
| Lectura PCAP | Sí | Sí | Sí |
| Decodificación de protocolos | Muy amplia | Muy amplia | Más limitada |
| Filtros de visualización | Sí | Sí | No equivalentes |
| Estadísticas de protocolos | Sí | Sí | Básicas |
| Automatización | Excelente | Limitada | Excelente |
| Exportación estructurada | Sí | Sí | Limitada |
| Análisis visual | No | Sí | No |

No son herramientas excluyentes.

Una estrategia habitual consiste en capturar con TShark, automatizar el procesamiento y abrir posteriormente el archivo PCAPNG con Wireshark cuando sea necesario inspeccionar visualmente un paquete.

## 1.4. Flujo de trabajo

```mermaid
flowchart TD
    A[Problema de red] --> B[Identificar interfaz]
    B --> C[Definir objetivo de captura]
    C --> D[Seleccionar filtros]
    D --> E[Capturar tráfico]
    E --> F[Guardar PCAPNG]
    F --> G[Analizar paquetes]
    G --> H[Aplicar filtros de visualización]
    H --> I[Obtener estadísticas]
    I --> J[Identificar causa probable]
    J --> K[Documentar resultados]
```

---

# 2. Conceptos fundamentales

Antes de utilizar TShark conviene comprender algunos conceptos básicos.

## 2.1. ¿Qué es un paquete?

Cuando dos dispositivos se comunican mediante una red, intercambian unidades de información.

Dependiendo de la capa de red, podemos hablar de:

- Tramas Ethernet.
- Paquetes IP.
- Segmentos TCP.
- Datagramas UDP.

Una captura de red permite observar estas unidades y sus cabeceras.

Por ejemplo, una comunicación HTTP sobre Ethernet podría contener:

```text
Ethernet
  └── IPv4
       └── TCP
            └── HTTP
```

Cada protocolo agrega información necesaria para que la comunicación funcione.

## 2.2. Modelo TCP/IP

El modelo TCP/IP permite entender cómo se organiza una comunicación.

| Capa | Protocolos habituales | Función |
|---|---|---|
| Aplicación | HTTP, DNS, SSH, DHCP, SMTP | Servicios y aplicaciones |
| Transporte | TCP, UDP | Comunicación entre procesos |
| Internet | IPv4, IPv6, ICMP | Direccionamiento y encaminamiento |
| Acceso a red | Ethernet, Wi-Fi, ARP | Transporte local |

TShark puede identificar y decodificar protocolos de todas estas capas.

## 2.3. Direcciones importantes

**Dirección IP:** identifica un dispositivo o interfaz dentro de una red IP.

**Dirección MAC:** identifica una interfaz en el ámbito de la capa de enlace.

**Puerto TCP/UDP:** identifica un servicio o proceso de comunicación.

Ejemplo:

```text
Origen:       192.168.1.20
Puerto origen: 51532

Destino:      192.168.1.100
Puerto destino: 22

Protocolo:    TCP
```

Esto podría representar una conexión SSH desde una computadora hacia un servidor.

## 2.4. Qué es una captura PCAP

Una captura PCAP almacena paquetes de red para analizarlos posteriormente.

Los formatos más habituales son:

- `.pcap`: formato clásico.
- `.pcapng`: formato más moderno utilizado por defecto por TShark.

PCAPNG permite almacenar información adicional, como comentarios y metadatos de interfaces.

Ventajas:

- Repetir análisis sin necesidad de capturar nuevamente.
- Compartir evidencias.
- Investigar incidentes.
- Automatizar informes.
- Comparar el comportamiento de una red en distintos momentos.

---

# 3. Instalación y configuración

## 3.1. Debian y Ubuntu

En distribuciones basadas en Debian:

```bash
sudo apt update
sudo apt install tshark
```

Durante la instalación puede aparecer una pregunta sobre si los usuarios sin privilegios pueden capturar paquetes.

Esta decisión depende de la política de seguridad del sistema.

Para una workstation personal puede ser conveniente habilitar la captura sin privilegios administrativos, siempre que se comprenda el alcance de los permisos otorgados.

## 3.2. Fedora

```bash
sudo dnf install wireshark-cli
```

## 3.3. Arch Linux

```bash
sudo pacman -S wireshark-cli
```

## 3.4. Verificar la instalación

```bash
tshark --version
```

Consultar la ayuda:

```bash
tshark --help
```

Consultar el manual:

```bash
man tshark
```

## 3.5. Permisos de captura

Capturar tráfico requiere acceso a las interfaces de red mediante las capacidades correspondientes del sistema operativo.

En Linux existen dos alternativas principales:

1. Ejecutar TShark con privilegios administrativos.
2. Configurar los permisos de captura mediante las capacidades y grupos correspondientes.

En Debian y Ubuntu, el paquete puede gestionar los permisos mediante el grupo `wireshark`.

Para comprobar la configuración:

```bash
getent group wireshark
```

Para agregar un usuario al grupo:

```bash
sudo usermod -aG wireshark "$USER"
```

Después hay que cerrar y volver a iniciar la sesión para aplicar la pertenencia al grupo.

**Importante:** pertenecer al grupo de captura otorga acceso a información potencialmente sensible de la red. No debe concederse indiscriminadamente.

No se recomienda resolver problemas de permisos otorgando capacidades amplias a binarios sin comprender las consecuencias.

---

# 4. Primeros pasos

## 4.1. Identificar las interfaces de red

Antes de capturar tráfico debemos saber qué interfaces están disponibles.

```bash
tshark -D
```

Ejemplo de salida:

```text
1. enp3s0
2. wlp2s0
3. lo
4. any
```

Interpretación:

| Interfaz | Descripción |
|---|---|
| enp3s0 | Ethernet |
| wlp2s0 | Wi-Fi |
| lo | Loopback |
| any | Captura sobre múltiples interfaces disponibles en Linux |

También podemos consultar las interfaces del sistema:

```bash
ip address
```

O utilizar:

```bash
ip link
```

## 4.2. Realizar la primera captura

```bash
sudo tshark -i enp3s0
```

La herramienta comenzará a mostrar los paquetes recibidos.

Para finalizar:

```text
Ctrl + C
```

## 4.3. Capturar una cantidad limitada de paquetes

```bash
sudo tshark -i enp3s0 -c 100
```

La opción `-c` establece el número máximo de paquetes que se capturarán.

## 4.4. Capturar durante un período determinado

```bash
sudo tshark -i enp3s0 -a duration:60
```

La captura finalizará después de 60 segundos.

## 4.5. Guardar la captura

```bash
sudo tshark -i enp3s0 -w captura.pcapng
```

El archivo se almacenará en formato PCAPNG.

Esta es una de las formas más recomendables de trabajar: primero capturar y guardar, después analizar.

## 4.6. Capturar y mostrar simultáneamente

```bash
sudo tshark -i enp3s0 -w captura.pcapng -P
```

La opción `-P` permite mostrar el resumen de los paquetes aunque también se estén guardando.

Para mostrar detalles:

```bash
sudo tshark -i enp3s0 -w captura.pcapng -V
```

---

# 5. Anatomía de un comando TShark

La estructura general es:

```bash
tshark [opciones] [filtros]
```

Ejemplo:

```bash
sudo tshark \
  -i enp3s0 \
  -f "tcp port 443" \
  -a duration:120 \
  -w https.pcapng
```

Descomposición:

| Parámetro | Función |
|---|---|
| `sudo` | Ejecuta con privilegios administrativos |
| `-i` | Selecciona la interfaz |
| `-f` | Define un filtro de captura |
| `-a` | Define una condición de finalización |
| `-w` | Guarda los paquetes |

## 5.1. Opciones fundamentales

| Opción | Descripción |
|---|---|
| `-h` | Ayuda |
| `-v` | Versión |
| `-D` | Lista interfaces |
| `-i` | Selecciona interfaz |
| `-f` | Filtro de captura |
| `-Y` | Filtro de visualización |
| `-c` | Limita cantidad de paquetes |
| `-a` | Condición de finalización |
| `-w` | Escribe una captura |
| `-r` | Lee una captura |
| `-V` | Muestra detalles de protocolos |
| `-O` | Muestra detalles de protocolos seleccionados |
| `-x` | Muestra datos hexadecimales y ASCII |
| `-q` | Suprime el resumen de paquetes |
| `-Q` | Suprime mensajes informativos adicionales |
| `-T` | Define el formato de salida |
| `-e` | Selecciona campos de salida |
| `-z` | Genera estadísticas |
| `-n` | Desactiva resolución de nombres |
| `-2` | Realiza análisis en dos pasadas |
| `-l` | Fuerza el vaciado de salida por paquete |

---

# 6. Captura de tráfico en tiempo real

## 6.1. Capturar todo el tráfico

```bash
sudo tshark -i enp3s0
```

## 6.2. Capturar desde todas las interfaces disponibles

En Linux:

```bash
sudo tshark -i any
```

Hay que tener presente que la captura sobre `any` puede utilizar un tipo de enlace distinto del de una interfaz Ethernet individual y que puede incluir información duplicada en determinados escenarios de red.

## 6.3. Capturar tráfico de una dirección IP

```bash
sudo tshark -i enp3s0 -f "host 192.168.1.50"
```

## 6.4. Capturar tráfico entre dos dispositivos

```bash
sudo tshark -i enp3s0 \
  -f "host 192.168.1.50 and host 192.168.1.100"
```

## 6.5. Capturar tráfico de un puerto

```bash
sudo tshark -i enp3s0 -f "port 443"
```

## 6.6. Capturar tráfico TCP

```bash
sudo tshark -i enp3s0 -f "tcp"
```

## 6.7. Capturar tráfico UDP

```bash
sudo tshark -i enp3s0 -f "udp"
```

## 6.8. Capturar tráfico ICMP

```bash
sudo tshark -i enp3s0 -f "icmp"
```

## 6.9. Capturar tráfico DNS

```bash
sudo tshark -i enp3s0 -f "port 53"
```

Esto incluye tanto DNS sobre UDP como DNS sobre TCP.

## 6.10. Capturar tráfico SSH

```bash
sudo tshark -i enp3s0 -f "tcp port 22"
```

## 6.11. Captura con límite de tamaño

```bash
sudo tshark -i enp3s0 \
  -a filesize:100000 \
  -w captura.pcapng
```

El tamaño se expresa en kilobytes.

## 6.12. Captura rotativa

Cuando una captura debe mantenerse durante períodos prolongados es conveniente dividirla en archivos.

```bash
sudo tshark -i enp3s0 \
  -b duration:300 \
  -b files:12 \
  -w monitoreo.pcapng
```

Esto genera archivos de cinco minutos y mantiene un máximo de doce archivos.

Cuando se alcanza el límite, comienza a reutilizarse el primer archivo.

Es una estrategia útil para monitoreo temporal y diagnóstico de incidentes.

---

# 7. Filtros de captura

Los filtros de captura determinan qué paquetes se almacenan.

Se utilizan mediante:

```bash
-f
```

Su sintaxis corresponde a Berkeley Packet Filter (BPF), utilizada por libpcap.

La principal ventaja es que permite reducir el volumen de tráfico desde el comienzo de la captura.

## 7.1. Filtros por dirección

| Objetivo | Filtro |
|---|---|
| Una IP | `host 192.168.1.10` |
| IP de origen | `src host 192.168.1.10` |
| IP de destino | `dst host 192.168.1.10` |
| Una red | `net 192.168.1.0/24` |
| Red de origen | `src net 192.168.1.0/24` |
| Red de destino | `dst net 192.168.1.0/24` |

Ejemplo:

```bash
sudo tshark -i enp3s0 -f "src host 192.168.1.50"
```

## 7.2. Filtros por puerto

| Objetivo | Filtro |
|---|---|
| Puerto 80 | `port 80` |
| Puerto 443 | `port 443` |
| Puerto 22 | `port 22` |
| Puerto origen 53 | `src port 53` |
| Puerto destino 443 | `dst port 443` |
| Rango de puertos | `portrange 8000-9000` |

## 7.3. Filtros por protocolo

```bash
-f "tcp"
```

```bash
-f "udp"
```

```bash
-f "icmp"
```

```bash
-f "arp"
```

## 7.4. Operadores lógicos

Los operadores permiten combinar condiciones.

| Operador | Significado |
|---|---|
| `and` | Ambas condiciones |
| `or` | Una u otra condición |
| `not` | Negación |

Ejemplos:

Capturar HTTP o HTTPS:

```bash
sudo tshark -i enp3s0 \
  -f "tcp port 80 or tcp port 443"
```

Excluir tráfico SSH:

```bash
sudo tshark -i enp3s0 \
  -f "not tcp port 22"
```

Capturar tráfico TCP de un dispositivo:

```bash
sudo tshark -i enp3s0 \
  -f "tcp and host 192.168.1.50"
```

## 7.5. Diferencias entre filtros BPF y filtros Wireshark

Esta distinción es fundamental.

| Característica | Captura `-f` | Visualización `-Y` |
|---|---|---|
| Sintaxis | BPF | Display Filter |
| Cuándo actúa | Durante la captura | Durante el análisis |
| Reduce paquetes almacenados | Sí | No, salvo que se exporte una selección |
| Capacidad de análisis | Limitada | Muy amplia |
| Ejemplo | `tcp port 443` | `tcp.port == 443` |

Ejemplo:

```bash
sudo tshark -i enp3s0 -f "tcp port 443"
```

Es diferente de:

```bash
tshark -r captura.pcapng -Y "tcp.port == 443"
```

El primer comando evita capturar tráfico que no coincida.

El segundo examina una captura existente y muestra únicamente los paquetes coincidentes.

---

# 8. Filtros de visualización

Los filtros de visualización son una de las funcionalidades más importantes de TShark.

Se utilizan mediante:

```bash
-Y
```

Comparten la sintaxis con los filtros de visualización de Wireshark.

## 8.1. Filtrar por dirección IP

```bash
tshark -r captura.pcapng \
  -Y "ip.addr == 192.168.1.50"
```

Origen:

```bash
tshark -r captura.pcapng \
  -Y "ip.src == 192.168.1.50"
```

Destino:

```bash
tshark -r captura.pcapng \
  -Y "ip.dst == 192.168.1.50"
```

Para IPv6:

```bash
tshark -r captura.pcapng \
  -Y "ipv6.addr == 2001:db8::10"
```

## 8.2. Filtrar por puertos

```bash
tshark -r captura.pcapng \
  -Y "tcp.port == 443"
```

```bash
tshark -r captura.pcapng \
  -Y "udp.port == 53"
```

## 8.3. Filtrar por protocolo

```bash
tshark -r captura.pcapng -Y "dns"
```

```bash
tshark -r captura.pcapng -Y "http"
```

```bash
tshark -r captura.pcapng -Y "ssh"
```

```bash
tshark -r captura.pcapng -Y "arp"
```

## 8.4. Filtrar errores TCP

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.flags"
```

También podemos buscar eventos particulares:

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.retransmission"
```

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.duplicate_ack"
```

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.lost_segment"
```

Estos indicadores son pistas de diagnóstico. No demuestran por sí solos que exista una falla de red.

## 8.5. Filtrar conexiones TCP establecidas

```bash
tshark -r captura.pcapng \
  -Y "tcp.flags.syn == 1 && tcp.flags.ack == 1"
```

## 8.6. Filtrar conexiones rechazadas o cerradas abruptamente

```bash
tshark -r captura.pcapng \
  -Y "tcp.flags.reset == 1"
```

## 8.7. Filtrar respuestas HTTP con errores

```bash
tshark -r captura.pcapng \
  -Y "http.response.code >= 400"
```

Errores del servidor:

```bash
tshark -r captura.pcapng \
  -Y "http.response.code >= 500"
```

## 8.8. Operadores de visualización

| Operador | Función |
|---|---|
| `==` | Igualdad |
| `!=` | Diferente |
| `>` | Mayor |
| `<` | Menor |
| `>=` | Mayor o igual |
| `<=` | Menor o igual |
| `&&` | AND |
| `||` | OR |
| `!` | NOT |
| `contains` | Contiene |
| `matches` | Coincide con expresión regular |
| `in` | Pertenece a un conjunto |

Ejemplos:

```bash
-Y "ip.addr == 192.168.1.10 && tcp.port == 443"
```

```bash
-Y "tcp.port in {22 80 443}"
```

```bash
-Y "ip.src != 192.168.1.1"
```

```bash
-Y "http.host contains \"example\""
```

## 8.9. Combinar filtros

Encontrar tráfico DNS de un dispositivo:

```bash
tshark -r captura.pcapng \
  -Y "dns && ip.addr == 192.168.1.50"
```

Encontrar conexiones HTTPS hacia una dirección:

```bash
tshark -r captura.pcapng \
  -Y "tcp.port == 443 && ip.addr == 192.168.1.100"
```

Encontrar retransmisiones TCP de un servidor:

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.retransmission && ip.src == 192.168.1.100"
```

---

# 9. Leer y analizar archivos PCAP

Una de las principales ventajas de TShark es que permite analizar capturas sin necesidad de estar conectado a la red donde fueron obtenidas.

## 9.1. Leer una captura

```bash
tshark -r captura.pcapng
```

## 9.2. Mostrar todos los detalles

```bash
tshark -r captura.pcapng -V
```

## 9.3. Mostrar únicamente determinados protocolos

```bash
tshark -r captura.pcapng -O dns,tcp
```

## 9.4. Mostrar bytes hexadecimales

```bash
tshark -r captura.pcapng -x
```

Esta opción muestra los bytes del paquete y su representación ASCII cuando corresponde.

## 9.5. Leer una cantidad limitada

```bash
tshark -r captura.pcapng -c 100
```

## 9.6. Leer aplicando un filtro

```bash
tshark -r captura.pcapng \
  -Y "dns"
```

## 9.7. Crear una nueva captura filtrada

```bash
tshark -r captura.pcapng \
  -Y "tcp.port == 443" \
  -w https-filtrado.pcapng
```

Esto genera un archivo nuevo que contiene únicamente los paquetes seleccionados.

Es importante conservar el archivo original como evidencia y realizar el análisis sobre copias cuando la captura tenga valor forense.

## 9.8. Análisis en dos pasadas

```bash
tshark -2 -r captura.pcapng
```

La opción `-2` realiza un análisis de dos pasadas.

Puede ser necesaria para calcular correctamente determinados campos que dependen de información posterior, como las relaciones entre solicitudes y respuestas.

No puede utilizarse en capturas en vivo ni en entradas que no permitan retroceder, como determinadas tuberías.

---

# 10. Interpretación de paquetes y protocolos

## 10.1. Estructura de un paquete

Una captura puede contener diferentes capas de información.

Ejemplo:

```text
Frame 15
  Ethernet II
    Source MAC
    Destination MAC
  Internet Protocol Version 4
    Source IP
    Destination IP
  Transmission Control Protocol
    Source Port
    Destination Port
    Sequence Number
    Acknowledgment Number
    Flags
  Hypertext Transfer Protocol
    Request Method
    Request URI
    Host
```

Para mostrar estos detalles:

```bash
tshark -r captura.pcapng -Y "tcp" -V
```

## 10.2. El establecimiento de TCP

TCP utiliza un mecanismo conocido como Three-Way Handshake.

```mermaid
sequenceDiagram
    participant C as Cliente
    participant S as Servidor

    C->>S: SYN
    S->>C: SYN + ACK
    C->>S: ACK
    Note over C,S: Conexión establecida
    C->>S: Datos
    S->>C: ACK
```

Los tres paquetes iniciales permiten establecer la conexión.

Filtros:

```bash
# SYN inicial
tcp.flags.syn == 1 && tcp.flags.ack == 0
```

```bash
# SYN + ACK
tcp.flags.syn == 1 && tcp.flags.ack == 1
```

```bash
# RST
tcp.flags.reset == 1
```

```bash
# FIN
tcp.flags.fin == 1
```

## 10.3. Interpretar problemas TCP

Algunos indicadores importantes:

| Indicador | Posible interpretación |
|---|---|
| SYN repetidos | El cliente no recibe respuesta o la conexión no progresa |
| SYN + ACK | El servidor responde a la solicitud inicial |
| RST | La conexión se reinicia abruptamente |
| Retransmission | Se retransmite información |
| Duplicate ACK | Se recibe un ACK repetido |
| Zero Window | El receptor anuncia que no puede aceptar más datos |
| Window Full | Se ha alcanzado el límite anunciado de ventana |

No hay que interpretar cada indicador de manera aislada. Es necesario estudiar el flujo completo, las direcciones, los tiempos y el contexto.

## 10.4. Identificar protocolos automáticamente

TShark utiliza disectores para reconocer protocolos.

La opción:

```bash
tshark -G protocols
```

permite consultar los protocolos conocidos por la instalación.

Para localizar un campo:

```bash
tshark -G fields | grep dns
```

Esto es especialmente útil cuando se construyen filtros o scripts.

---

# 11. Análisis de protocolos habituales

## 11.1. DNS

DNS permite resolver nombres de dominio en direcciones IP.

Ejemplo de consulta:

```text
Cliente: 192.168.1.50
Servidor: 192.168.1.1
Consulta: example.com
```

Capturar DNS:

```bash
sudo tshark -i enp3s0 -f "port 53" -w dns.pcapng
```

Analizar consultas:

```bash
tshark -r dns.pcapng -Y "dns"
```

Mostrar nombres consultados:

```bash
tshark -r dns.pcapng \
  -Y "dns.flags.response == 0" \
  -T fields \
  -e dns.qry.name
```

Mostrar respuestas:

```bash
tshark -r dns.pcapng \
  -Y "dns.flags.response == 1"
```

Identificar errores:

```bash
tshark -r dns.pcapng \
  -Y "dns.flags.rcode != 0"
```

Algunos códigos DNS relevantes:

| Código | Significado |
|---|---|
| 0 | NoError |
| 1 | FormErr |
| 2 | ServFail |
| 3 | NXDomain |
| 5 | Refused |

Caso práctico: un usuario informa que no puede acceder a una aplicación por su nombre de dominio.

Hay que comprobar:

1. Si se genera una consulta DNS.
2. Si llega al servidor DNS.
3. Si existe una respuesta.
4. Si la respuesta contiene una dirección válida.
5. Si el cliente intenta conectarse a la dirección obtenida.

## 11.2. HTTP

HTTP es un protocolo de aplicación utilizado para intercambiar recursos web.

Capturar:

```bash
sudo tshark -i enp3s0 -f "tcp port 80" -w http.pcapng
```

Analizar solicitudes:

```bash
tshark -r http.pcapng -Y "http.request"
```

Mostrar métodos:

```bash
tshark -r http.pcapng \
  -Y "http.request" \
  -T fields \
  -e ip.src \
  -e http.request.method \
  -e http.host \
  -e http.request.uri
```

Mostrar códigos HTTP:

```bash
tshark -r http.pcapng \
  -Y "http.response" \
  -T fields \
  -e ip.src \
  -e http.response.code
```

Los métodos más habituales:

- GET
- POST
- PUT
- PATCH
- DELETE
- HEAD
- OPTIONS

Códigos HTTP importantes:

| Código | Significado |
|---|---|
| 200 | OK |
| 301 | Redirección permanente |
| 302 | Redirección temporal |
| 400 | Solicitud incorrecta |
| 401 | No autenticado |
| 403 | Prohibido |
| 404 | Recurso no encontrado |
| 500 | Error interno |
| 502 | Bad Gateway |
| 503 | Servicio no disponible |
| 504 | Gateway Timeout |

**Nota:** HTTP sin cifrar puede exponer contenido de solicitudes y respuestas, incluidas credenciales y datos personales. No se deben distribuir capturas HTTP sin revisar su contenido.

## 11.3. HTTPS y TLS

HTTPS utiliza TLS para proteger la comunicación HTTP.

Capturar:

```bash
sudo tshark -i enp3s0 -f "tcp port 443" -w https.pcapng
```

Analizar:

```bash
tshark -r https.pcapng -Y "tls"
```

Mostrar mensajes de handshake:

```bash
tshark -r https.pcapng \
  -Y "tls.handshake"
```

Buscar Client Hello:

```bash
tshark -r https.pcapng \
  -Y "tls.handshake.type == 1"
```

Buscar Server Hello:

```bash
tshark -r https.pcapng \
  -Y "tls.handshake.type == 2"
```

Extraer nombres de servidor cuando estén disponibles:

```bash
tshark -r https.pcapng \
  -Y "tls.handshake.extensions_server_name" \
  -T fields \
  -e tls.handshake.extensions_server_name
```

TLS cifra los datos de aplicación. Por tanto, una captura convencional no permite leer directamente el contenido HTTP protegido.

Sin embargo, es posible estudiar:

- Direcciones de origen y destino.
- Puertos.
- Establecimiento de conexiones.
- Certificados cuando se transmiten y son visibles.
- Versiones y parámetros negociados.
- SNI cuando no está protegido.
- Tiempos de respuesta.
- Errores de handshake.

La visibilidad puede estar limitada por mecanismos como TLS 1.3 y Encrypted Client Hello (ECH).

## 11.4. SSH

SSH permite conexiones remotas cifradas.

Capturar:

```bash
sudo tshark -i enp3s0 -f "tcp port 22" -w ssh.pcapng
```

Analizar:

```bash
tshark -r ssh.pcapng -Y "ssh"
```

Buscar conexiones:

```bash
tshark -r ssh.pcapng \
  -Y "tcp.port == 22"
```

Se puede identificar:

- Intentos de conexión.
- Establecimiento TCP.
- Intercambio inicial de versiones.
- Negociación de algoritmos.
- Duración aproximada de conexiones.
- Interrupciones.

No se pueden recuperar las credenciales ni los comandos transmitidos mediante una captura convencional de una sesión SSH correctamente cifrada.

## 11.5. DHCP

DHCP permite asignar automáticamente parámetros de red.

Capturar:

```bash
sudo tshark -i enp3s0 -f "udp port 67 or udp port 68" -w dhcp.pcapng
```

Analizar:

```bash
tshark -r dhcp.pcapng -Y "dhcp"
```

El proceso habitual:

```mermaid
sequenceDiagram
    participant C as Cliente
    participant S as Servidor DHCP

    C->>S: DHCP Discover
    S->>C: DHCP Offer
    C->>S: DHCP Request
    S->>C: DHCP ACK
```

Los mensajes permiten investigar:

- Ausencia de servidores DHCP.
- Asignaciones incorrectas.
- Conflictos de direccionamiento.
- Renovaciones.
- Servidores DHCP no autorizados.

## 11.6. ARP

ARP permite asociar direcciones IPv4 con direcciones MAC dentro de una red local.

Capturar:

```bash
sudo tshark -i enp3s0 -f "arp"
```

Analizar:

```bash
tshark -r captura.pcapng -Y "arp"
```

Buscar solicitudes:

```bash
tshark -r captura.pcapng \
  -Y "arp.opcode == 1"
```

Buscar respuestas:

```bash
tshark -r captura.pcapng \
  -Y "arp.opcode == 2"
```

ARP es importante para detectar:

- Dispositivos desconocidos.
- Solicitudes reiteradas.
- Respuestas inconsistentes.
- Posibles situaciones de ARP spoofing.

## 11.7. ICMP

ICMP se utiliza para mensajes de control y diagnóstico de red.

Capturar:

```bash
sudo tshark -i enp3s0 -f "icmp"
```

Analizar:

```bash
tshark -r captura.pcapng -Y "icmp"
```

Filtrar solicitudes:

```bash
tshark -r captura.pcapng \
  -Y "icmp.type == 8"
```

Filtrar respuestas:

```bash
tshark -r captura.pcapng \
  -Y "icmp.type == 0"
```

Estadísticas de tiempo de respuesta:

```bash
tshark -r captura.pcapng -q -z icmp,srt
```

Esta información puede ayudar a investigar conectividad y tiempos de respuesta.

---

# 12. Estadísticas y análisis de conversaciones

TShark no solamente muestra paquetes individuales. También permite obtener información agregada sobre el tráfico.

Las estadísticas se solicitan mediante:

```bash
-z
```

## 12.1. Jerarquía de protocolos

```bash
tshark -r captura.pcapng -q -z io,phs
```

Muestra la distribución del tráfico por protocolo.

Permite identificar rápidamente cuáles son los protocolos predominantes.

Ejemplo conceptual:

```text
Protocol Hierarchy Statistics

eth
  ip
    tcp
      http
      tls
    udp
      dns
      quic
```

## 12.2. Conversaciones

Una conversación representa el intercambio de tráfico entre dos extremos.

Conversaciones TCP:

```bash
tshark -r captura.pcapng -q -z conv,tcp
```

Conversaciones UDP:

```bash
tshark -r captura.pcapng -q -z conv,udp
```

Conversaciones IP:

```bash
tshark -r captura.pcapng -q -z conv,ip
```

Esto permite detectar los dispositivos que más se comunican y las conexiones con mayor volumen.

## 12.3. Endpoints

Para identificar los extremos de comunicación:

```bash
tshark -r captura.pcapng -q -z endpoints,ip
```

TCP:

```bash
tshark -r captura.pcapng -q -z endpoints,tcp
```

UDP:

```bash
tshark -r captura.pcapng -q -z endpoints,udp
```

## 12.4. Estadísticas DNS

```bash
tshark -r captura.pcapng -q -z dns,tree
```

## 12.5. Estadísticas HTTP

```bash
tshark -r captura.pcapng -q -z http,stat
```

Permite observar la distribución de métodos HTTP y códigos de respuesta.

## 12.6. Estadísticas de retransmisiones TCP

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.retransmission" \
  -q -z io,phs
```

También puede utilizarse:

```bash
tshark -r captura.pcapng \
  -Y "tcp.analysis.flags"
```

## 12.7. Estadísticas de tráfico por intervalos

```bash
tshark -r captura.pcapng \
  -q -z io,stat,1
```

El número indica el intervalo en segundos.

Por ejemplo:

```bash
tshark -r captura.pcapng \
  -q -z io,stat,10
```

Genera estadísticas cada diez segundos.

## 12.8. Estadísticas TCP

```bash
tshark -r captura.pcapng \
  -q -z tcp,stat
```

Consultar las estadísticas disponibles:

```bash
tshark -z help
```

Las opciones estadísticas disponibles dependen de la versión y de los protocolos compilados en la instalación.

---

# 13. Exportación de datos

Una de las grandes ventajas de TShark es que permite extraer información estructurada para utilizarla con otras herramientas.

## 13.1. Exportar a texto

```bash
tshark -r captura.pcapng > analisis.txt
```

## 13.2. Exportar campos específicos

Utilizamos:

```bash
-T fields
```

Ejemplo:

```bash
tshark -r captura.pcapng \
  -T fields \
  -e frame.number \
  -e ip.src \
  -e ip.dst \
  -e tcp.srcport \
  -e tcp.dstport
```

Esto permite construir informes sin procesar toda la salida detallada.

## 13.3. Exportar a CSV

```bash
tshark -r captura.pcapng \
  -T fields \
  -E header=y \
  -E separator=, \
  -E quote=d \
  -E occurrence=a \
  -e frame.number \
  -e frame.time \
  -e ip.src \
  -e ip.dst \
  -e tcp.srcport \
  -e tcp.dstport \
  > trafico.csv
```

El archivo puede abrirse con LibreOffice Calc, Excel o procesarse con Python.

## 13.4. Exportar a JSON

```bash
tshark -r captura.pcapng -T json > captura.json
```

Para JSON reducido:

```bash
tshark -r captura.pcapng \
  -T json \
  -j "ip tcp dns" \
  > captura.json
```

## 13.5. Exportar a JSON para análisis automatizado

```bash
tshark -r captura.pcapng \
  -T ek \
  > eventos.jsonl
```

El formato EK está orientado a la integración con herramientas de procesamiento de eventos.

## 13.6. Exportar objetos HTTP

TShark puede extraer objetos transmitidos mediante protocolos compatibles.

Por ejemplo:

```bash
mkdir -p objetos-http

tshark -r captura.pcapng \
  --export-objects http,objetos-http
```

Esto puede permitir recuperar recursos HTTP que se encuentren disponibles en la captura.

La extracción debe realizarse sobre archivos de confianza y en un entorno controlado: los objetos recuperados pueden ser maliciosos.

---

# 14. Diagnóstico de problemas de red

Este apartado reúne procedimientos prácticos para problemas habituales.

## 14.1. Un equipo no tiene conectividad

Objetivo: determinar si el dispositivo está transmitiendo paquetes y si recibe respuestas.

Capturar:

```bash
sudo tshark -i enp3s0 \
  -w conectividad.pcapng
```

Analizar ARP:

```bash
tshark -r conectividad.pcapng -Y "arp"
```

Analizar ICMP:

```bash
tshark -r conectividad.pcapng -Y "icmp"
```

Analizar DNS:

```bash
tshark -r conectividad.pcapng -Y "dns"
```

Analizar TCP:

```bash
tshark -r conectividad.pcapng -Y "tcp"
```

Interpretación:

- Si no aparecen paquetes salientes, investigar la interfaz y la configuración local.
- Si aparecen solicitudes ARP sin respuestas, investigar conectividad de capa 2, VLAN, direccionamiento o el dispositivo de destino.
- Si DNS falla, investigar el servidor y la configuración de resolución.
- Si TCP envía SYN sin recibir respuesta, investigar el destino, el enrutamiento y los firewalls.

## 14.2. Un servidor no responde

Supongamos:

```text
Servidor: 192.168.1.100
Puerto:   443
```

Capturar:

```bash
sudo tshark -i enp3s0 \
  -f "host 192.168.1.100 and tcp port 443" \
  -w servidor.pcapng
```

Analizar SYN:

```bash
tshark -r servidor.pcapng \
  -Y "tcp.flags.syn == 1"
```

Analizar RST:

```bash
tshark -r servidor.pcapng \
  -Y "tcp.flags.reset == 1"
```

Buscar retransmisiones:

```bash
tshark -r servidor.pcapng \
  -Y "tcp.analysis.retransmission"
```

## 14.3. Una aplicación funciona lentamente

Hay que observar:

- Tiempo de establecimiento TCP.
- Tiempo entre solicitud y respuesta.
- Retransmisiones.
- Ventanas TCP.
- Tiempo de respuesta del servidor.
- Posibles problemas de resolución DNS.

Para HTTP:

```bash
tshark -r aplicacion.pcapng \
  -Y "http.request || http.response"
```

Para TCP:

```bash
tshark -r aplicacion.pcapng \
  -Y "tcp.analysis.flags"
```

Una respuesta lenta no necesariamente implica un problema de red. Puede estar originada en el servidor, la aplicación, la base de datos o servicios externos.

## 14.4. Problemas de DNS

```bash
tshark -r captura.pcapng \
  -Y "dns"
```

Buscar respuestas negativas:

```bash
tshark -r captura.pcapng \
  -Y "dns.flags.response == 1 && dns.flags.rcode != 0"
```

Buscar consultas sin una respuesta visible:

```bash
tshark -r captura.pcapng \
  -Y "dns.flags.response == 0"
```

La ausencia de respuesta dentro de una captura no demuestra por sí sola que el servidor DNS no haya respondido: hay que verificar que la captura cubra ambos sentidos de la comunicación y el intervalo relevante.

## 14.5. Investigar problemas de MTU

Buscar fragmentación IPv4:

```bash
tshark -r captura.pcapng \
  -Y "ip.flags.mf == 1 || ip.frag_offset > 0"
```

Buscar mensajes ICMP relacionados con MTU:

```bash
tshark -r captura.pcapng \
  -Y "icmp.type == 3 && icmp.code == 4"
```

En IPv6:

```bash
tshark -r captura.pcapng \
  -Y "icmpv6.type == 2"
```

Estos mensajes pueden ayudar a identificar problemas de Path MTU Discovery.

## 14.6. Investigar un posible problema de VLAN

Para observar etiquetas VLAN:

```bash
tshark -r captura.pcapng \
  -Y "vlan"
```

Mostrar identificadores:

```bash
tshark -r captura.pcapng \
  -Y "vlan" \
  -T fields \
  -e vlan.id
```

La visibilidad de etiquetas depende del punto donde se captura el tráfico. En un puerto de acceso de un switch puede no observarse la etiqueta VLAN aunque el dispositivo pertenezca a esa VLAN.

---

# 15. Análisis de seguridad

TShark es una herramienta útil para investigar comportamientos anómalos y analizar evidencias de red.

No reemplaza un IDS/IPS ni una plataforma SIEM, pero puede complementar ambos.

## 15.1. Detectar conexiones a puertos inusuales

```bash
tshark -r captura.pcapng \
  -Y "tcp && tcp.dstport > 1024"
```

No todo puerto alto es sospechoso. Es necesario contextualizar los destinos y los servicios.

## 15.2. Identificar múltiples intentos de conexión

```bash
tshark -r captura.pcapng \
  -Y "tcp.flags.syn == 1 && tcp.flags.ack == 0"
```

Puede utilizarse para investigar:

- Escaneos.
- Conexiones reiteradas.
- Intentos de acceso.
- Comportamientos automatizados.

## 15.3. Detectar posibles escaneos de puertos

Un escaneo puede producir conexiones a numerosos puertos de un mismo destino.

```bash
tshark -r captura.pcapng \
  -Y "tcp.flags.syn == 1 && tcp.flags.ack == 0" \
  -T fields \
  -e ip.src \
  -e ip.dst \
  -e tcp.dstport
```

Para un análisis cuantitativo conviene agrupar las conexiones por origen y destino utilizando herramientas externas.

## 15.4. Buscar posibles anomalías DNS

```bash
tshark -r captura.pcapng \
  -Y "dns"
```

Indicadores que merecen investigación:

- Consultas excesivamente frecuentes.
- Dominios inusuales.
- Respuestas NXDOMAIN reiteradas.
- Consultas hacia servidores DNS no autorizados.
- Nombres de dominio con características anómalas.

## 15.5. Buscar conexiones reiniciadas

```bash
tshark -r captura.pcapng \
  -Y "tcp.flags.reset == 1"
```

Los paquetes RST pueden ser normales. Su concentración o distribución puede revelar comportamientos que requieren investigación.

## 15.6. Detectar posibles anomalías ARP

```bash
tshark -r captura.pcapng \
  -Y "arp"
```

Conviene investigar si una misma dirección IP aparece asociada a distintas direcciones MAC en un intervalo reducido.

Una captura aislada no siempre permite demostrar un ataque ARP spoofing.

## 15.7. Análisis de tráfico sospechoso

Un procedimiento general:

```mermaid
flowchart TD
    A[Obtener captura] --> B[Identificar dispositivos]
    B --> C[Analizar conversaciones]
    C --> D[Identificar destinos inusuales]
    D --> E[Analizar protocolos]
    E --> F[Buscar anomalías]
    F --> G[Correlacionar con logs]
    G --> H[Documentar evidencias]
```

## 15.8. Precauciones forenses

Cuando una captura se utiliza como evidencia:

- Conservar el archivo original.
- Registrar fecha y hora.
- Documentar interfaz y punto de captura.
- Registrar filtros utilizados.
- Calcular un hash SHA-256.
- Trabajar sobre copias.
- Restringir el acceso a la evidencia.
- Evitar modificar el archivo original.

Calcular el hash:

```bash
sha256sum captura.pcapng
```

---

# 16. Automatización y scripting

Una de las principales ventajas de TShark es su integración con herramientas de automatización.

## 16.1. Captura automatizada con Bash

```bash
#!/usr/bin/env bash

set -euo pipefail

INTERFACE="enp3s0"
OUTPUT_DIR="/var/log/network-captures"

mkdir -p "$OUTPUT_DIR"

TIMESTAMP=$(date +%Y%m%d_%H%M%S)

OUTPUT_FILE="$OUTPUT_DIR/capture_${TIMESTAMP}.pcapng"

tshark \
  -i "$INTERFACE" \
  -a duration:300 \
  -w "$OUTPUT_FILE"

sha256sum "$OUTPUT_FILE" \
  > "${OUTPUT_FILE}.sha256"

echo "Captura finalizada: $OUTPUT_FILE"
```

Este script:

1. Define la interfaz.
2. Crea un directorio de almacenamiento.
3. Genera un nombre con fecha y hora.
4. Captura durante cinco minutos.
5. Calcula el hash del archivo.

Debe ejecutarse con los permisos de captura correspondientes.

## 16.2. Extraer conexiones TCP mediante Bash

```bash
#!/usr/bin/env bash

set -euo pipefail

PCAP="${1:?Uso: $0 captura.pcapng}"

tshark -r "$PCAP" \
  -Y "tcp" \
  -T fields \
  -E header=y \
  -E separator=, \
  -E quote=d \
  -e frame.time \
  -e ip.src \
  -e tcp.srcport \
  -e ip.dst \
  -e tcp.dstport
```

Ejecución:

```bash
./tcp-report.sh captura.pcapng
```

## 16.3. Procesar capturas con Python

Instalar Python y sus herramientas de trabajo según la distribución utilizada.

Ejemplo:

```python
import csv
import subprocess
import sys

pcap = sys.argv[1]

command = [
    "tshark",
    "-r", pcap,
    "-Y", "dns",
    "-T", "fields",
    "-E", "header=y",
    "-E", "separator=\t",
    "-e", "frame.time",
    "-e", "ip.src",
    "-e", "ip.dst",
    "-e", "dns.qry.name",
]

result = subprocess.run(
    command,
    check=True,
    capture_output=True,
    text=True,
)

rows = list(csv.reader(
    result.stdout.splitlines(),
    delimiter="\t",
))

with open("dns-report.csv", "w", newline="") as file:
    writer = csv.writer(file)
    writer.writerows(rows)

print("Informe generado: dns-report.csv")
```

Ejecución:

```bash
python3 dns_report.py captura.pcapng
```

## 16.4. Automatizar estadísticas

```bash
#!/usr/bin/env bash

PCAP="${1:?Debe especificarse un archivo PCAP}"

echo "=== Jerarquía de protocolos ==="
tshark -r "$PCAP" -q -z io,phs

echo
echo "=== Conversaciones TCP ==="
tshark -r "$PCAP" -q -z conv,tcp

echo
echo "=== Endpoints IP ==="
tshark -r "$PCAP" -q -z endpoints,ip

echo
echo "=== Estadísticas DNS ==="
tshark -r "$PCAP" -q -z dns,tree
```

Este procedimiento genera un resumen inicial de una captura.

---

# 17. Capturas remotas

TShark puede utilizarse en servidores remotos, incluso cuando no existe un entorno gráfico.

Esto resulta especialmente útil en infraestructura Linux.

## 17.1. Capturar en un servidor mediante SSH

Una alternativa sencilla es ejecutar TShark remotamente y guardar la captura en el servidor.

```bash
ssh administrador@192.168.1.100 \
  'sudo tshark -i eth0 -a duration:60 -w -' \
  > servidor.pcapng
```

El tráfico PCAPNG se transmite por la salida estándar de SSH y se almacena localmente.

La configuración de sudo debe permitir la ejecución autorizada del comando.

## 17.2. Analizar un servidor sin instalar Wireshark gráfico

En un servidor Debian:

```bash
sudo tshark -i eth0 -f "tcp port 443" -w /tmp/https.pcapng
```

Después se puede transferir:

```bash
scp administrador@192.168.1.100:/tmp/https.pcapng .
```

Y analizar localmente:

```bash
tshark -r https.pcapng
```

## 17.3. Capturar en varios puntos

En redes complejas puede ser conveniente realizar capturas simultáneas:

- En el cliente.
- En el servidor.
- En una interfaz de firewall.
- En un punto de distribución o monitoreo.

Esto permite comparar dónde desaparecen los paquetes o cuánto tiempo tardan en atravesar distintos segmentos.

---

# 18. Optimización y buenas prácticas

## 18.1. Desactivar resolución de nombres

```bash
tshark -n -r captura.pcapng
```

Evita determinadas resoluciones de nombres y servicios.

Esto reduce consultas externas y puede acelerar el análisis.

Es especialmente conveniente para scripts reproducibles.

## 18.2. Evitar capturas innecesariamente grandes

En lugar de:

```bash
sudo tshark -i enp3s0 -w todo.pcapng
```

Conviene seleccionar el tráfico relevante:

```bash
sudo tshark -i enp3s0 \
  -f "host 192.168.1.100" \
  -w servidor.pcapng
```

Sin embargo, no hay que filtrar demasiado pronto si todavía no se conoce el origen del problema.

## 18.3. Aumentar el buffer de captura

```bash
sudo tshark -i enp3s0 \
  -B 32 \
  -w captura.pcapng
```

Establece un buffer de captura solicitado de 32 MiB.

Puede ayudar a reducir pérdidas de paquetes en entornos con tráfico elevado, aunque el sistema o el controlador pueden limitar el tamaño efectivo.

## 18.4. Limitar la cantidad de datos capturados

```bash
sudo tshark -i enp3s0 \
  -s 128 \
  -w captura.pcapng
```

La opción `-s` establece el tamaño máximo de captura por paquete.

Un valor reducido disminuye el volumen almacenado, pero puede eliminar información necesaria para analizar protocolos de aplicación.

No conviene reducirlo sin conocer las necesidades del análisis.

## 18.5. Usar filtros de captura cuando sea posible

Los filtros de captura reducen el trabajo de procesamiento y almacenamiento.

Los filtros de visualización son más flexibles, pero requieren que el paquete haya sido capturado previamente.

## 18.6. Cuidado con las capturas de larga duración

Una captura continua puede consumir mucho espacio de almacenamiento.

Se recomienda:

- Usar rotación de archivos.
- Establecer límites de tamaño.
- Definir políticas de retención.
- Supervisar el almacenamiento.
- Restringir los permisos.
- Evitar capturar datos sensibles innecesariamente.

---

# 19. Casos prácticos completos

## Caso 1. Investigar por qué un equipo no puede acceder a Internet

**Escenario:**

Un equipo tiene dirección `192.168.1.50`, pero no puede navegar.

### Paso 1: capturar tráfico

```bash
sudo tshark -i enp3s0 -w internet.pcapng
```

### Paso 2: investigar ARP

```bash
tshark -r internet.pcapng -Y "arp"
```

Buscar si el equipo obtiene respuesta de la puerta de enlace.

### Paso 3: investigar DNS

```bash
tshark -r internet.pcapng \
  -Y "dns && ip.addr == 192.168.1.50"
```

### Paso 4: investigar conexiones HTTPS

```bash
tshark -r internet.pcapng \
  -Y "tcp.port == 443 && ip.addr == 192.168.1.50"
```

### Paso 5: interpretar

| Resultado | Investigación |
|---|---|
| No aparecen solicitudes | Revisar configuración local y punto de captura |
| ARP sin respuesta | Revisar conectividad local, VLAN y gateway |
| DNS sin respuesta | Revisar resolución y servidores DNS |
| DNS correcto, TCP sin respuesta | Revisar firewall, rutas y destino |
| TCP establecido, aplicación falla | Revisar TLS y aplicación |

## Caso 2. Un servidor web responde con errores 500

**Escenario:**

Servidor `192.168.1.100`.

### Captura

```bash
sudo tshark -i enp3s0 \
  -f "host 192.168.1.100 and tcp port 80" \
  -w web.pcapng
```

### Buscar errores HTTP

```bash
tshark -r web.pcapng \
  -Y "http.response.code >= 500"
```

### Extraer códigos y URI

```bash
tshark -r web.pcapng \
  -Y "http.response" \
  -T fields \
  -e frame.time \
  -e ip.src \
  -e http.response.code \
  -e http.request.uri
```

### Interpretación

Los errores 500 indican que el servidor HTTP devolvió un error interno.

TShark permite observar el intercambio de red, pero la causa real puede encontrarse en los logs de la aplicación, del servidor web o de sus dependencias.

## Caso 3. Detectar retransmisiones TCP

**Escenario:**

Una aplicación presenta lentitud intermitente.

### Captura

```bash
sudo tshark -i enp3s0 -w retransmisiones.pcapng
```

### Filtrar retransmisiones

```bash
tshark -r retransmisiones.pcapng \
  -Y "tcp.analysis.retransmission"
```

### Mostrar origen y destino

```bash
tshark -r retransmisiones.pcapng \
  -Y "tcp.analysis.retransmission" \
  -T fields \
  -e frame.time \
  -e ip.src \
  -e ip.dst \
  -e tcp.srcport \
  -e tcp.dstport
```

### Interpretación

Las retransmisiones pueden estar relacionadas con:

- Pérdida de paquetes.
- Congestión.
- Problemas de enlaces.
- Interfaces saturadas.
- Problemas de conectividad intermitente.

Hay que considerar también capturas incompletas, puntos de observación y posibles limitaciones del propio mecanismo de captura.

## Caso 4. Investigar un posible escaneo de puertos

**Escenario:**

Se sospecha que una computadora está realizando conexiones a numerosos puertos de un servidor.

### Buscar SYN iniciales

```bash
tshark -r seguridad.pcapng \
  -Y "tcp.flags.syn == 1 && tcp.flags.ack == 0" \
  -T fields \
  -e ip.src \
  -e ip.dst \
  -e tcp.dstport
```

### Interpretación

Si un mismo origen genera solicitudes hacia numerosos puertos de un destino, puede tratarse de un escaneo.

Es necesario analizar el volumen, la frecuencia, las respuestas y el comportamiento del dispositivo antes de concluir que existe actividad maliciosa.

## Caso 5. Investigar un problema DHCP

**Escenario:**

Un equipo no recibe dirección IP.

### Captura

```bash
sudo tshark -i enp3s0 \
  -f "udp port 67 or udp port 68" \
  -w dhcp.pcapng
```

### Analizar

```bash
tshark -r dhcp.pcapng -Y "dhcp"
```

### Interpretación

| Mensaje observado | Significado |
|---|---|
| Discover sin Offer | No se observa respuesta del servidor |
| Offer sin Request | El cliente no continúa el proceso |
| Request sin ACK | No se observa confirmación |
| ACK | Asignación confirmada |

También hay que investigar si existen varios servidores DHCP respondiendo en la misma red.

## Caso 6. Analizar el tráfico de un servidor Proxmox o Linux

**Escenario:**

Un servidor Linux aloja varios servicios y presenta problemas de comunicación.

### Capturar tráfico hacia el servidor

```bash
sudo tshark -i vmbr0 \
  -f "host 192.168.1.100" \
  -w servidor-linux.pcapng
```

### Analizar conversaciones

```bash
tshark -r servidor-linux.pcapng \
  -q -z conv,tcp
```

### Analizar protocolos

```bash
tshark -r servidor-linux.pcapng \
  -q -z io,phs
```

### Analizar retransmisiones

```bash
tshark -r servidor-linux.pcapng \
  -Y "tcp.analysis.flags"
```

### Analizar tráfico VLAN

```bash
tshark -r servidor-linux.pcapng \
  -Y "vlan"
```

**Consideración:** en Proxmox, la interfaz de captura determina qué tráfico puede observarse. Una captura en un bridge, una interfaz física y una interfaz de un contenedor pueden mostrar perspectivas diferentes. El tráfico entre máquinas virtuales o contenedores puede no ser visible en el punto elegido.

---

# 20. Ejercicios de aprendizaje

Estos ejercicios permiten adquirir experiencia sin necesidad de intervenir sobre una red productiva.

## Nivel 1: primeros pasos

1. Instalar TShark.
2. Consultar la versión.
3. Listar las interfaces.
4. Realizar una captura de 100 paquetes.
5. Guardar la captura.
6. Leer el archivo guardado.

Comandos principales:

```bash
tshark -v
tshark -D
sudo tshark -i enp3s0 -c 100
sudo tshark -i enp3s0 -c 100 -w ejercicio1.pcapng
tshark -r ejercicio1.pcapng
```

## Nivel 2: filtros

1. Capturar tráfico DNS.
2. Filtrar una dirección IP.
3. Mostrar únicamente TCP.
4. Identificar conexiones al puerto 443.
5. Buscar paquetes ICMP.
6. Buscar retransmisiones.

## Nivel 3: análisis

1. Obtener la jerarquía de protocolos.
2. Obtener conversaciones TCP.
3. Identificar los principales endpoints.
4. Exportar consultas DNS.
5. Generar un CSV.
6. Analizar errores HTTP.

## Nivel 4: automatización

1. Crear un script de captura.
2. Configurar una duración automática.
3. Generar un archivo PCAPNG.
4. Calcular su hash.
5. Extraer estadísticas.
6. Generar un informe en CSV.

## Laboratorio recomendado

Para aprender es conveniente utilizar:

- Una computadora Linux.
- Una máquina virtual Linux.
- Un servidor web local.
- Un servicio DNS de laboratorio.
- Dos dispositivos en una red virtual.

El tráfico puede generarse mediante herramientas como `ping`, `curl`, `dig`, `ssh` y `iperf3`.

---

# 21. Referencia rápida de comandos

## Captura

| Objetivo | Comando |
|---|---|
| Listar interfaces | `tshark -D` |
| Capturar interfaz | `sudo tshark -i eth0` |
| Capturar 100 paquetes | `sudo tshark -i eth0 -c 100` |
| Capturar 60 segundos | `sudo tshark -i eth0 -a duration:60` |
| Guardar PCAPNG | `sudo tshark -i eth0 -w captura.pcapng` |
| Capturar TCP | `sudo tshark -i eth0 -f "tcp"` |
| Capturar DNS | `sudo tshark -i eth0 -f "port 53"` |
| Capturar HTTPS | `sudo tshark -i eth0 -f "tcp port 443"` |

## Lectura

| Objetivo | Comando |
|---|---|
| Leer archivo | `tshark -r captura.pcapng` |
| Ver detalles | `tshark -r captura.pcapng -V` |
| Ver bytes | `tshark -r captura.pcapng -x` |
| Mostrar DNS | `tshark -r captura.pcapng -Y "dns"` |
| Mostrar TCP | `tshark -r captura.pcapng -Y "tcp"` |
| Mostrar HTTP | `tshark -r captura.pcapng -Y "http"` |
| Mostrar retransmisiones | `tshark -r captura.pcapng -Y "tcp.analysis.retransmission"` |

## Estadísticas

| Objetivo | Comando |
|---|---|
| Jerarquía de protocolos | `tshark -r captura.pcapng -q -z io,phs` |
| Conversaciones TCP | `tshark -r captura.pcapng -q -z conv,tcp` |
| Conversaciones UDP | `tshark -r captura.pcapng -q -z conv,udp` |
| Endpoints IP | `tshark -r captura.pcapng -q -z endpoints,ip` |
| Estadísticas DNS | `tshark -r captura.pcapng -q -z dns,tree` |
| Estadísticas HTTP | `tshark -r captura.pcapng -q -z http,stat` |
| Estadísticas ICMP | `tshark -r captura.pcapng -q -z icmp,srt` |
| Ayuda de estadísticas | `tshark -z help` |

## Exportación

| Objetivo | Comando |
|---|---|
| Texto | `tshark -r captura.pcapng > salida.txt` |
| CSV | `tshark -r captura.pcapng -T fields ...` |
| JSON | `tshark -r captura.pcapng -T json` |
| JSON EK | `tshark -r captura.pcapng -T ek` |
| Exportar objetos HTTP | `tshark -r captura.pcapng --export-objects http,directorio` |

---

# 22. Glosario

| Término | Definición |
|---|---|
| TShark | Analizador de protocolos por línea de comandos |
| Wireshark | Analizador de protocolos con interfaz gráfica |
| PCAP | Formato de almacenamiento de capturas |
| PCAPNG | Formato de captura de nueva generación |
| Packet | Paquete de red |
| Frame | Trama de red |
| Capture Filter | Filtro aplicado durante la captura |
| Display Filter | Filtro aplicado durante el análisis |
| BPF | Berkeley Packet Filter |
| Endpoint | Extremo de una comunicación |
| Conversation | Intercambio entre dos extremos |
| Dissector | Componente que interpreta un protocolo |
| TCP | Protocolo de transporte orientado a conexión |
| UDP | Protocolo de transporte sin conexión |
| DNS | Sistema de resolución de nombres |
| DHCP | Protocolo de configuración dinámica de hosts |
| ARP | Protocolo de resolución de direcciones IPv4 a MAC |
| ICMP | Protocolo de control y diagnóstico |
| TLS | Protocolo criptográfico de seguridad |
| Retransmission | Reenvío de datos TCP |
| Handshake | Intercambio inicial para establecer una comunicación |
| SNI | Server Name Indication |
| MTU | Maximum Transmission Unit |
| IDS | Sistema de detección de intrusiones |
| SIEM | Plataforma de gestión y correlación de eventos de seguridad |

---

# 23. Recursos oficiales y documentación complementaria

## Documentación principal

1. **OpenWebinars — TShark: Qué es y primeros pasos**

   https://openwebinars.net/blog/tshark-que-es-y-primeros-pasos/

   Introducción conceptual, instalación y primeros comandos.

2. **Wireshark — Manual oficial de TShark**

   https://www.wireshark.org/docs/man-pages/tshark.html

   Referencia completa de opciones, parámetros, filtros y estadísticas.

3. **TShark.dev**

   https://tshark.dev/

   Guía práctica para capturar, procesar, analizar y automatizar capturas desde la línea de comandos.

## Recursos adicionales recomendados

4. **Wireshark — Display Filter Reference**

   https://www.wireshark.org/docs/dfref/

   Referencia de los campos disponibles para construir filtros de visualización.

5. **Wireshark — Documentación oficial**

   https://www.wireshark.org/docs/

   Manuales y documentación general del proyecto.

6. **Wireshark — User's Guide**

   https://www.wireshark.org/docs/wsug_html_chunked/

   Explicaciones detalladas sobre captura, análisis, filtros y protocolos.

---

# Conclusión

TShark es mucho más que una alternativa de terminal a Wireshark. Es una herramienta de análisis de red que permite integrar la inspección de paquetes dentro de procesos de administración, diagnóstico y automatización.

Para aprovecharla correctamente conviene dominar progresivamente cinco capacidades:

1. Capturar tráfico de manera controlada.
2. Construir filtros de captura y visualización.
3. Interpretar protocolos y conversaciones.
4. Obtener estadísticas y extraer información estructurada.
5. Automatizar análisis repetibles.

El objetivo no debe ser simplemente aprender comandos, sino desarrollar una metodología para responder preguntas concretas sobre el comportamiento de una red.

**Regla fundamental:** una captura útil no es necesariamente la que contiene más paquetes, sino la que permite obtener evidencia suficiente para responder la pregunta técnica que motivó el análisis.
