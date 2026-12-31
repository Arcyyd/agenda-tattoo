// Reçoit les notifications de rappel, même application fermée.
self.addEventListener("push",e=>{
  let m={};try{m=e.data.json()}catch{}
  e.waitUntil(self.registration.showNotification(m.title||"Mon agenda",{body:m.body||"",icon:"agenda-512.png"}));
});
self.addEventListener("notificationclick",e=>{
  e.notification.close();
  e.waitUntil(clients.matchAll({type:"window"}).then(w=>w[0]?w[0].focus():clients.openWindow("./")));
});
