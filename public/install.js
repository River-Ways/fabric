(function () {
  var button = document.getElementById('install-button')
  var status = document.getElementById('install-status')
  var help = document.getElementById('install-help')
  var installPrompt = null
  function explain(message) { help.textContent = message; help.hidden = false }
  function isStandalone() {
    return window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true
  }
  if ('serviceWorker' in navigator) {
    window.addEventListener('load', function () {
      navigator.serviceWorker.register('/sw.js').catch(function () {
        status.textContent = 'Direct installation is unavailable in this browser. You can still open Avenize on the web.'
      })
    })
  }
  if (isStandalone()) {
    status.textContent = 'Avenize is already installed on this device.'
    button.textContent = 'Already installed'
    button.disabled = true
  } else {
    status.textContent = 'Choose Install Avenize when your browser offers it, or follow the device instructions below.'
    button.disabled = false
  }
  window.addEventListener('beforeinstallprompt', function (event) {
    event.preventDefault()
    installPrompt = event
    button.disabled = false
    status.textContent = 'This browser can install Avenize directly.'
    button.textContent = 'Install Avenize'
  })
  window.addEventListener('appinstalled', function () {
    installPrompt = null
    button.textContent = 'Installed'
    button.disabled = true
    status.textContent = 'Avenize is installed. Open it from your apps or home screen.'
    explain('Installation complete.')
  })
  button.addEventListener('click', async function () {
    if (isStandalone()) {
      explain('Avenize is already installed on this device.')
      return
    }
    if (installPrompt) {
      button.disabled = true
      try {
        await installPrompt.prompt()
        var choice = await installPrompt.userChoice
        explain(choice && choice.outcome === 'accepted' ? 'Avenize is being installed.' : 'Installation was not completed. You can try again from your browser menu.')
      } catch {
        explain('Your browser could not start installation. Use its menu or continue in the web app.')
      } finally {
        installPrompt = null
        button.disabled = false
      }
      return
    }
    var ua = navigator.userAgent || ''
    if (/iPad|iPhone|iPod/.test(ua)) {
      explain('In Safari, tap Share, then choose Add to Home Screen. If you are using another browser, open this page in Safari first.')
    } else if (/Android/i.test(ua)) {
      explain('In Chrome, open the ⋮ menu and choose Install app or Add to Home screen.')
    } else {
      explain('In Chrome or Edge, select the install icon in the address bar, or open the browser menu and choose Install Avenize. If your browser does not support app installation, use Open the web app.')
    }
  })
})()
