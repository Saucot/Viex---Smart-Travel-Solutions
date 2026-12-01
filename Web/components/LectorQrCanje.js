"use client";
import { useEffect, useRef, useState } from "react";
import { detectarSoporteLectorQr } from "../lib/cupones-canje";

function mensajeErrorCamara(error) {
  const nombre = String(error?.name || "");
  if (nombre === "NotAllowedError" || nombre === "PermissionDeniedError") {
    return "Permiso de cámara denegado. Habilita el acceso o ingresa el token UUID manualmente.";
  }
  if (nombre === "NotFoundError" || nombre === "DevicesNotFoundError") {
    return "No se detectó una cámara disponible. Ingresa o pega el token UUID manualmente.";
  }
  if (nombre === "NotReadableError" || nombre === "TrackStartError") {
    return "La cámara está en uso por otra aplicación. Ciérrala o ingresa el UUID manualmente.";
  }
  return "No se pudo iniciar la cámara para escanear QR. Usa el campo manual para ingresar el UUID.";
}

export default function LectorQrCanje({
  activo,
  deshabilitado = false,
  onDetectarCodigo,
  onCerrar,
}) {
  const videoRef = useRef(null);
  const streamRef = useRef(null);
  const timerRef = useRef(null);
  const detectandoRef = useRef(false);
  const yaEmitidoRef = useRef(false);
  const onDetectarRef = useRef(onDetectarCodigo);

  const [estado, setEstado] = useState("inactivo");
  const [mensajeEstado, setMensajeEstado] = useState("");

  useEffect(() => {
    onDetectarRef.current = onDetectarCodigo;
  }, [onDetectarCodigo]);

  useEffect(() => {
    const detenerCamara = () => {
      if (timerRef.current) {
        clearInterval(timerRef.current);
        timerRef.current = null;
      }
      detectandoRef.current = false;
      if (streamRef.current) {
        streamRef.current.getTracks().forEach((track) => track.stop());
        streamRef.current = null;
      }
      if (videoRef.current) {
        videoRef.current.srcObject = null;
      }
    };

    if (!activo || deshabilitado) {
      detenerCamara();
      setEstado("inactivo");
      setMensajeEstado("");
      return undefined;
    }

    let cancelado = false;
    yaEmitidoRef.current = false;

    const iniciar = async () => {
      setEstado("iniciando");
      setMensajeEstado("Iniciando cámara...");

      const soporte = await detectarSoporteLectorQr();
      if (cancelado) return;

      if (!soporte.disponible) {
        setEstado("no_compatible");
        setMensajeEstado(soporte.mensaje);
        return;
      }

      try {
        const stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: { ideal: "environment" } },
          audio: false,
        });

        if (cancelado) {
          stream.getTracks().forEach((track) => track.stop());
          return;
        }

        streamRef.current = stream;
        if (videoRef.current) {
          videoRef.current.srcObject = stream;
          await videoRef.current.play().catch(() => {});
        }

        const detector = new window.BarcodeDetector({ formats: ["qr_code"] });
        if (cancelado) {
          detenerCamara();
          return;
        }

        setEstado("escaneando");
        setMensajeEstado("Apunta la cámara al QR individual del cupón del cliente.");

        const escanearCuadro = async () => {
          if (cancelado || yaEmitidoRef.current || detectandoRef.current) return;
          const video = videoRef.current;
          if (!video || video.readyState < 2) return;

          detectandoRef.current = true;
          try {
            const codigos = await detector.detect(video);
            if (cancelado || yaEmitidoRef.current || !Array.isArray(codigos)) return;

            const hallado = codigos.find(
              (item) => typeof item?.rawValue === "string" && item.rawValue.trim().length > 0
            );
            if (hallado) {
              yaEmitidoRef.current = true;
              detenerCamara();
              onDetectarRef.current?.(hallado.rawValue.trim());
            }
          } catch {
            // Ignora errores transitorios de fotograma mientras el video continúa activo.
          } finally {
            detectandoRef.current = false;
          }
        };

        timerRef.current = setInterval(escanearCuadro, 250);
      } catch (err) {
        if (cancelado) return;
        detenerCamara();
        setEstado("error");
        setMensajeEstado(mensajeErrorCamara(err));
      }
    };

    iniciar();

    return () => {
      cancelado = true;
      detenerCamara();
    };
  }, [activo, deshabilitado]);

  if (!activo) return null;

  const mostrarVideo = estado === "iniciando" || estado === "escaneando";

  return (
    <div className="mt-3 p-3 bg-white border rounded-lg">
      <div className="flex items-center justify-between gap-2 mb-2">
        <span className="text-xs font-semibold text-slate-700">
          Lector QR por cámara
        </span>
        {typeof onCerrar === "function" && (
          <button
            type="button"
            onClick={onCerrar}
            className="text-xs text-slate-600 hover:text-slate-900 underline"
          >
            Cerrar
          </button>
        )}
      </div>

      {mostrarVideo && (
        <div className="mb-2 overflow-hidden rounded border bg-slate-900 max-w-xs">
          <video
            ref={videoRef}
            playsInline
            muted
            autoPlay
            className="w-full h-48 object-cover"
          />
        </div>
      )}

      {mensajeEstado && (
        <p
          className={`text-xs ${
            estado === "error" || estado === "no_compatible"
              ? "text-amber-700"
              : "text-slate-500"
          }`}
        >
          {mensajeEstado}
        </p>
      )}
    </div>
  );
}
