// LiveView handles all gameplay events; JavaScript is only the LiveView transport
// and an optional clipboard helper. There are no custom Phoenix Channels.
(function () {
  if (!window.Phoenix || !window.LiveView) {
    console.error("Phoenix/LiveView no disponibles. Ejecuta mix setup para copiar los bundles.");
    return;
  }
  const csrf = document.querySelector('meta[name="csrf-token"]').getAttribute('content');
  const hooks = {
    CopyInvite: {
      mounted() {
        this.copy = async () => {
          try {
            await navigator.clipboard.writeText(window.location.href);
            this.el.textContent = 'ENLACE COPIADO';
          } catch (_error) {
            window.prompt('Copia el enlace de la sala:', window.location.href);
          }
        };
        this.el.addEventListener('click', this.copy);
      },
      destroyed() { this.el.removeEventListener('click', this.copy); }
    }
  };
  const liveSocket = new window.LiveView.LiveSocket('/live', window.Phoenix.Socket, {
    params: { _csrf_token: csrf },
    hooks
  });
  liveSocket.connect();
  window.liveSocket = liveSocket;
})();
