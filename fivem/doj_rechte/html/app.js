const ansicht = document.getElementById('ansicht');
const blatt = document.getElementById('blatt');

function schliessen() {
  if (ansicht.hidden) return;
  ansicht.hidden = true;
  fetch(`https://${GetParentResourceName()}/schliessen`, { method: 'POST', body: '{}' });
}

window.addEventListener('message', ({ data }) => {
  if (data.aktion !== 'oeffnen') return;
  ansicht.hidden = false;
  blatt.scrollTop = 0;
  blatt.focus();
});

window.addEventListener('keyup', (e) => {
  if (e.key === 'Escape') schliessen();
});

document.getElementById('zu').addEventListener('click', schliessen);

// Klick neben das Fenster schließt ebenfalls
ansicht.addEventListener('mousedown', (e) => {
  if (e.target === ansicht) schliessen();
});
