"""Descubrimiento UDP local para ESP32 Zunpi.

Solo responde al mensaje exacto ZUNPI_DISCOVER_V1. Puerto UDP 8002.
No expone contraseñas ni cambia las rutas HTTP existentes.
"""
import asyncio
import logging
import socket

CONSULTA = b"ZUNPI_DISCOVER_V1"
PUERTO_UDP = 8002


class DescubrimientoESP32(asyncio.DatagramProtocol):
    def connection_made(self, transport):
        self.transport = transport
        logging.info("Zunpi: descubrimiento ESP32 UDP 8002 activo")

    def datagram_received(self, data, addr):
        if data != CONSULTA:
            return
        ip_origen = addr[0]
        # Elegir interfaz local que Linux utiliza para llegar a este ESP32.
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as ruta:
                ruta.connect((ip_origen, 9))
                ip_local = ruta.getsockname()[0]
            if ip_local.startswith("127.") or ip_local == "0.0.0.0":
                return
            self.transport.sendto(
                ("ZUNPI_SERVER_V1|http://{}:8001".format(ip_local)).encode(), addr
            )
        except OSError as exc:
            logging.debug("Zunpi: no se pudo responder descubrimiento ESP32: %s", exc)


async def iniciar_descubrimiento_esp32():
    """Si el UDP 8002 está ocupado, no interrumpe el juego ni FastAPI."""
    try:
        transporte, _ = await asyncio.get_running_loop().create_datagram_endpoint(
            DescubrimientoESP32, local_addr=("0.0.0.0", PUERTO_UDP)
        )
        return transporte
    except OSError as exc:
        logging.warning("Zunpi: descubrimiento UDP 8002 no disponible: %s", exc)
        return None
