    // Previously this control linked to the web app while being labelled
    // "Install Avenize", which promised an install flow it did not start.
    // It now drives the real install prompt when the browser offers one and
    // otherwise tells the user exactly which browser menu to use.
    (function () {
      var btn = document.getElementById('install-btn')
      var hint = document.getElementById('install-hint')
      var promptEvent = null

      function show(text) {
        hint.textContent = text
        hint.hidden = false
      }

      window.addEventListener('beforeinstallprompt', function (e) {
        e.preventDefault()
        promptEvent = e
      })

      window.addEventListener('appinstalled', function () {
        show('Avenize is installed. Open it from your home screen.')
        btn.disabled = true
      })

      btn.addEventListener('click', function () {
        if (promptEvent) {
          promptEvent.prompt()
          promptEvent.userChoice.then(function () { promptEvent = null })
          return
        }
        var ua = navigator.userAgent || ''
        var isIos = /iPad|iPhone|iPod/.test(ua)
        var standalone = window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true
        if (standalone) {
          show('Avenize is already installed on this device.')
          return
        }
        show(isIos
          ? 'In Safari, tap the Share button, then choose Add to Home Screen.'
          : 'Open your browser menu (⋮) and choose Install app or Add to Home screen.')
      })
    })()
