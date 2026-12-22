// LiveView handles gameplay. Client hooks handle browser-only features.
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

  const soundPreference = 'agora-pixel-brew:board-sound';
  const soundNotes = new Map([
    ['place', [392]],
    ['merge', [392, 523]],
    ['special', [440, 587, 784]],
    ['chain', [330, 440, 587, 880]],
    ['game_over', [523, 392, 262]]
  ]);

  const hooks = {
    BoardSound: {
      mounted() {
        this.online = true;
        this.muted = false;
        try {
          this.muted = localStorage.getItem(soundPreference) === 'off';
        } catch (_error) {
          // The control still works for this visit if storage is blocked.
        }

        this.AudioContext = window.AudioContext || window.webkitAudioContext;
        this.el.disabled = !this.AudioContext;
        this.updateButton();
        this.onInteraction = event => {
          if (event.isTrusted && event.target !== this.el && !this.el.contains(event.target)) {
            this.activateAudio();
          }
        };
        this.toggle = event => {
          if (!event.isTrusted) return;
          this.muted = !this.muted;
          this.updateButton();
          try {
            localStorage.setItem(soundPreference, this.muted ? 'off' : 'on');
          } catch (_error) {
            // Keep the current preference in memory.
          }
          if (this.muted) this.stopAudio();
          else this.activateAudio();
        };
        this.el.addEventListener('click', this.toggle);
        document.addEventListener('click', this.onInteraction, true);
        this.handleEvent('board-sound', ({effect}) => this.playEffect(effect));
      },
      updateButton() {
        this.el.setAttribute('aria-pressed', String(!this.muted));
        this.el.querySelector('[data-sound-state]').textContent = this.muted ? 'no' : 'sí';
      },
      activateAudio() {
        if (!this.AudioContext || this.muted) return;
        try {
          const audio = this.audio ??= new this.AudioContext();
          if (audio.state !== 'running') audio.resume().catch(() => {});
        } catch (_error) {
          // The browser can block audio creation or playback.
        }
      },
      playEffect(effect) {
        const audio = this.audio;
        const notes = soundNotes.get(effect);
        if (!this.online || this.muted || audio?.state !== 'running' || !notes) return;

        const output = this.output ??= audio.createGain().connect(audio.destination);
        const start = audio.currentTime;
        notes.forEach((frequency, index) => {
          const time = start + index * 0.065;
          const tone = audio.createOscillator();
          const envelope = audio.createGain();
          tone.type = effect === 'special' || effect === 'chain' ? 'triangle' : 'sine';
          tone.frequency.value = frequency;
          envelope.gain.setValueAtTime(0.0001, time);
          envelope.gain.exponentialRampToValueAtTime(0.12, time + 0.012);
          envelope.gain.exponentialRampToValueAtTime(0.0001, time + 0.12);
          tone.connect(envelope).connect(output);
          tone.start(time);
          tone.stop(time + 0.12);
          tone.onended = () => {
            tone.disconnect();
            envelope.disconnect();
          };
        });
      },
      stopAudio() {
        this.output?.disconnect();
        this.output = null;
      },
      disconnected() {
        this.online = false;
        this.stopAudio();
      },
      reconnected() { this.online = true; },
      destroyed() {
        document.removeEventListener('click', this.onInteraction, true);
        this.el.removeEventListener('click', this.toggle);
        this.stopAudio();
        this.audio?.close().catch(() => {});
      }
    },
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
