// LiveView handles all gameplay events; JavaScript is only the LiveView transport
// and an optional clipboard helper. There are no custom Phoenix Channels.
(function () {
  if (!window.Phoenix || !window.LiveView) {
    console.error("Phoenix/LiveView no disponibles. Ejecuta mix setup para copiar los bundles.");
    return;
  }
  const csrf = document.querySelector('meta[name="csrf-token"]').getAttribute('content');
  let reconnectDraft = null;
  let dismissedProfilePath = null;
  document.addEventListener('click', event => {
    if (event.target.closest('#open-profile')) dismissedProfilePath = null;
  }, true);

  const hooks = {
    ProfileConnection: {
      mounted() {
        this.online = true;
        this.elapsed = 0;
        this.lastTick = performance.now();
        this.timer = setInterval(() => {
          const now = performance.now();
          if (this.online && !document.hidden && this.el.dataset.eligible === 'true' && this.el.dataset.active === 'true') {
            this.elapsed += Math.min(now - this.lastTick, 1000);
            if (this.elapsed >= Number(this.el.dataset.promptMs)) {
              this.elapsed = 0;
              this.pushEvent('profile_timer', {}, () => {});
            }
          }
          this.lastTick = now;
        }, 250);
        if (reconnectDraft || dismissedProfilePath === window.location.pathname) this.resync();
      },
      disconnected() {
        this.online = false;
        const dialog = document.querySelector('#profile-dialog[open]');
        if (dialog) {
          reconnectDraft = {
            path: window.location.pathname,
            attrs: {
              name: dialog.querySelector('#profile_name')?.value,
              phone: dialog.querySelector('#profile_phone')?.value,
              contact: dialog.querySelector('#profile_contact')?.checked ?? false
            }
          };
        }
        this.el.querySelector('#offline-status').hidden = false;
      },
      reconnected() {
        this.online = true;
        this.el.querySelector('#offline-status').hidden = true;
        this.resync();
      },
      resync() {
        const path = window.location.pathname;
        const draft = reconnectDraft?.path === path ? reconnectDraft.attrs : null;
        this.pushEvent('profile_reconnect', {
          draft,
          dismissed: dismissedProfilePath === path
        }, () => { reconnectDraft = null; });
      },
      destroyed() { clearInterval(this.timer); }
    },
    GameDialog: {
      mounted() {
        this.previousFocus = document.activeElement;
        this.online = true;
        if (this.el.id === 'profile-dialog') {
          this.handleEvent('restore_profile_phone_focus', ({id}) => {
            requestAnimationFrame(() => this.el.querySelector(`#${CSS.escape(id)}`)?.focus());
          });
        }
        this.dismiss = (event) => {
          event.preventDefault();
          if (this.el.id === 'profile-dialog') {
            dismissedProfilePath = window.location.pathname;
            reconnectDraft = null;
          }
          if (this.online) this.pushEvent(this.el.dataset.dismiss, {}, () => {});
          else {
            this.dismissedOffline = true;
            this.el.close();
          }
        };
        this.dismissButton = this.el.querySelector('[data-dismiss-button]');
        this.dismissButton.addEventListener('click', this.dismiss);
        this.el.addEventListener('cancel', this.dismiss);
        this.el.showModal();
      },
      updated() {
        if (!this.el.open && !this.dismissedOffline) this.el.showModal();
        this.setOnline(this.online);
      },
      setOnline(online) {
        this.online = online;
        const fields = this.el.querySelector('[data-fields]');
        fields.inert = !online;
        fields.querySelector('button[type="submit"]').disabled = !online;
        this.el.querySelector('[data-offline]').hidden = online;
      },
      disconnected() { this.setOnline(false); },
      reconnected() {
        this.setOnline(true);
        if (this.dismissedOffline) this.pushEvent(this.el.dataset.dismiss, {}, () => {});
      },
      destroyed() {
        this.el.removeEventListener('cancel', this.dismiss);
        this.dismissButton.removeEventListener('click', this.dismiss);
        if (this.el.open) this.el.close();
        const origin = this.previousFocus;
        const fallback = document.querySelector('#open-profile, #restart-game');
        if (origin?.isConnected && origin !== document.body && !origin.disabled) origin.focus();
        else fallback?.focus();
      }
    },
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
