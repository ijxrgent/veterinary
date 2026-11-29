// CloudFront Function: completa las rutas para que S3 encuentre el archivo.
//   /servicios/cirugia   ->  /servicios/cirugia/index.html
//   /servicios/cirugia/  ->  /servicios/cirugia/index.html
//   /logo/logo-negro.png ->  sin cambios (tiene extensión)
function handler(event) {
  var request = event.request;
  var uri = request.uri;

  if (uri.endsWith('/')) {
    request.uri += 'index.html';
  } else if (!uri.split('/').pop().includes('.')) {
    request.uri += '/index.html';
  }

  return request;
}