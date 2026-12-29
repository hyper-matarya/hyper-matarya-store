// Staff app build 20261229-mobile2: navigation always revalidates from the network.
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || event.request.mode !== 'navigate') return;
  const url = new URL(event.request.url);
  const scope = new URL(self.registration.scope);
  if (url.origin !== scope.origin || (url.pathname !== scope.pathname && url.pathname !== scope.pathname + 'index.html')) return;
  event.respondWith(fetch(event.request,{cache:'no-store'}).catch(() => new Response(
    '<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>إدارة الهايبر</title><style>body{font-family:Tahoma,Arial,sans-serif;text-align:center;margin:20vh 24px;color:#176326;background:#f3f7f4}a{color:#176326}</style><h1>لا يوجد اتصال بالإنترنت</h1><p>اتصل بالإنترنت لفتح تطبيق إدارة الهايبر وعرض أحدث البيانات.</p><p><a href="' + scope.pathname + '">إعادة المحاولة</a></p></html>',
    {status:503,headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'}}
  )));
});

self.addEventListener('push',event=>{
  let data={};
  try{data=event.data?.json()||{}}catch{}
  const title=typeof data.title==='string'?data.title.slice(0,120):'تنبيه جديد';
  const scope=self.registration.scope;
  event.waitUntil(self.registration.showNotification(title,{
    body:'افتح تطبيق إدارة الهايبر للاطلاع على التفاصيل.',
    icon:scope+'icon-192.png',
    badge:scope+'icon-192.png',
    tag:typeof data.tag==='string'?data.tag.slice(0,80):'hm-staff-alert',
    dir:'rtl',lang:'ar',data:{url:scope+'?alerts=1'}
  }));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  event.waitUntil((async()=>{
    const scope=self.registration.scope;
    const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});
    const existing=windows.find(c=>c.url.startsWith(scope));
    if(existing){existing.postMessage({type:'hm-staff-open-alerts'});await existing.focus();}
    else await self.clients.openWindow(scope+'?alerts=1');
  })());
});
