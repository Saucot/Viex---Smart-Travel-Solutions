import "./globals.css";

export const metadata = { title: "VIEX B2B", description: "Portal de comercios afiliados" };

export default function RootLayout({ children }) {
  return (
    <html lang="es">
      <body className="bg-slate-50 text-slate-800">{children}</body>
    </html>
  );
}
