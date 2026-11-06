export default function Perfil() {
  return (
    <>
      <h1 className="text-2xl font-bold mb-6">Perfil del negocio</h1>
      <div className="bg-white rounded-xl shadow p-6 space-y-4 max-w-lg">
        <input className="w-full border rounded p-2" placeholder="Nombre del negocio" />
        <input className="w-full border rounded p-2" placeholder="Giro (restaurante, hotel, artesanías)" />
        <input className="w-full border rounded p-2" placeholder="Dirección" />
        <button className="bg-viex-blue text-white rounded px-4 py-2">Guardar</button>
      </div>
    </>
  );
}
