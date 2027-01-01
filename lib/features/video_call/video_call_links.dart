import 'dart:convert';

import '../nutra_member/sessions/sessions_theme.dart';

/// Rules for opening the Nutricare video-coaching room inside the app.
///
/// The call itself is the existing web room (`/nutra/video-coaching/:id`,
/// mediasoup + socket.io) — the same room members and the web app join — so
/// the app does not run a second video system. It is shown in an in-app
/// WebView that is signed in with the user's current app session.

const String _callPath = '/nutra/video-coaching/';

const Set<String> _localHosts = {'localhost', '127.0.0.1', '0.0.0.0'};

/// Turns a join URL from the server into an absolute https URL on the web
/// origin (relative paths and local-dev hosts are re-homed). Returns '' when
/// the value is unusable.
String resolveVideoCallUrl(
  String raw, {
  String origin = SessionsTheme.webOrigin,
}) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  if (s.startsWith('/')) return '$origin$s';
  final uri = Uri.tryParse(s);
  if (uri == null) return '';
  if (uri.scheme == 'http' || uri.scheme == 'https') {
    if (_localHosts.contains(uri.host.toLowerCase())) {
      return Uri.parse(
        '$origin${uri.path}',
      ).replace(query: uri.query.isEmpty ? null : uri.query).toString();
    }
    return s;
  }
  if (!uri.hasScheme) return '$origin/$s';
  return '';
}

/// Resolves the canonical Nutricare video-coaching room URL for a session or
/// appointment so Admin, Trainer, and Member always enter the exact same room.
String resolveSessionVideoCallUrl(
  String sessionId, {
  dynamic responseData,
  bool isAppointment = false,
  String origin = SessionsTheme.webOrigin,
}) {
  final cleanId = sessionId.trim();
  String candidate = '';
  if (responseData is Map) {
    final data = responseData['data'] is Map
        ? responseData['data'] as Map
        : responseData;
    final session = data['session'] is Map ? data['session'] as Map : null;
    candidate =
        (data['url'] ??
                data['meetingUrl'] ??
                data['videoUrl'] ??
                data['roomUrl'] ??
                session?['meetingUrl'] ??
                '')
            .toString()
            .trim();
  }

  String resolved = resolveVideoCallUrl(candidate, origin: origin);
  if (resolved.isEmpty && cleanId.isNotEmpty) {
    resolved = '$origin$_callPath$cleanId';
  }
  if (resolved.isEmpty) return '';

  final uri = Uri.tryParse(resolved);
  if (isAppointment &&
      cleanId.isNotEmpty &&
      uri != null &&
      uri.path == '$_callPath$cleanId' &&
      uri.queryParameters['isAppointment'] != 'true') {
    final nextParams = Map<String, String>.from(uri.queryParameters)
      ..['isAppointment'] = 'true';
    return uri.replace(queryParameters: nextParams).toString();
  }
  return resolved;
}

/// True for the Nutricare call room, which opens in-app. Anything else (a
/// third-party meeting link) keeps opening outside the app.
bool isInAppVideoCallUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  final segs = uri.pathSegments;
  final i = segs.indexOf('video-coaching');
  // Needs a room id after `/nutra/video-coaching/`.
  return i > 0 &&
      segs[i - 1] == 'nutra' &&
      i + 1 < segs.length &&
      segs[i + 1].trim().isNotEmpty;
}

bool _sameSiteHost(String a, String b) {
  String norm(String h) => h.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  return norm(a) == norm(b);
}

/// Where the in-app call WebView has navigated.
enum CallNavigation {
  /// Still inside the call room (or the bootstrap page).
  inCall,

  /// The web app sent the user to its login page: the session was not
  /// accepted. The app must not show that page.
  loginRedirect,

  /// The room navigated away (End call / leave): close the call screen.
  leftCall,
}

/// [reachedCall] is true once the room itself has loaded; before that the
/// bare origin is the bootstrap page, afterwards it means the room was left.
CallNavigation classifyCallNavigation(
  String callUrl,
  String url, {
  bool reachedCall = false,
}) {
  final current = Uri.tryParse(url);
  final call = Uri.tryParse(callUrl);
  if (current == null || call == null) return CallNavigation.inCall;
  if (current.scheme != 'http' && current.scheme != 'https') {
    return CallNavigation.inCall; // about:blank / data: during bootstrap
  }
  final path = current.path.toLowerCase();
  if (path == '/login' ||
      path.startsWith('/login/') ||
      path == '/signin' ||
      path == '/nutraadmin/login') {
    return CallNavigation.loginRedirect;
  }
  if (_sameSiteHost(current.host, call.host) && path.contains(_callPath)) {
    return CallNavigation.inCall;
  }
  // The bootstrap document is served at the bare origin.
  if (!reachedCall &&
      _sameSiteHost(current.host, call.host) &&
      (path.isEmpty || path == '/') &&
      current.query.isEmpty) {
    return CallNavigation.inCall;
  }
  return CallNavigation.leftCall;
}

/// Bootstrap page, loaded with the call's origin as its base URL. It hands
/// the app's session to the web app exactly the way the web app stores its
/// own login (`localStorage.token`, validated by `/auth/me`), drops any
/// cached user from an earlier session in this WebView so the identity is
/// re-read for this token, then opens the call room. The token never appears
/// in a URL.
String videoCallBootstrapHtml({
  required String token,
  required String callUrl,
}) {
  final t = jsonEncode(token);
  final u = jsonEncode(callUrl);
  return '<!DOCTYPE html><html><head><meta name="viewport" '
      'content="width=device-width,initial-scale=1"></head>'
      '<body style="background:#F7F7F2"><script>'
      'try{localStorage.setItem("token",$t);'
      'localStorage.removeItem("user");'
      'localStorage.removeItem("activeOrganizationId");}catch(e){}'
      'location.replace($u);'
      '</script></body></html>';
}

/// Origin (scheme://host[:port]) of [url], used as the bootstrap base URL.
String videoCallOrigin(String url) {
  final uri = Uri.parse(url);
  return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
}

/// Injected once the call room page has loaded (before the room opens the
/// camera). The web room has no camera switch and captures at the browser
/// default, so this:
/// * remembers the room's peer connections, so a flipped camera can be
///   swapped into the live call (`RTCRtpSender.replaceTrack`);
/// * opens the camera on the selected side at a phone-friendly
///   640x480 / 24 fps, which keeps the 3-layer simulcast encode light and
///   the call smooth on mid-range phones;
/// * un-mirrors the self view while the back camera is on;
/// * releases the previous camera + microphone capture before the room
///   opens a new one. The room opens the devices twice while joining; on
///   Android the second microphone capture can be left silent while the
///   first still holds the mic, so the other side could not hear this user.
const String videoCallMediaHookJs = r'''
(function(){
if(window.__NUTRA_MEDIA_HOOK__)return;window.__NUTRA_MEDIA_HOOK__=true;
if(!window.__NUTRA_FACING__)window.__NUTRA_FACING__='user';
var pcs=window.__NUTRA_PCS__=window.__NUTRA_PCS__||[];
var P=window.RTCPeerConnection&&window.RTCPeerConnection.prototype;
if(P){['addTransceiver','addTrack','createOffer','createAnswer','setLocalDescription','setRemoteDescription','getSenders'].forEach(function(m){
var o=P[m];if(typeof o!=='function')return;
P[m]=function(){if(pcs.indexOf(this)===-1)pcs.push(this);return o.apply(this,arguments);};});}
var md=navigator.mediaDevices;
var inUse=function(t){return pcs.some(function(pc){
if(pc.signalingState==='closed')return false;
try{return pc.getSenders().some(function(s){return s.track===t;});}catch(e){return false;}});};
if(md&&md.getUserMedia){var g=md.getUserMedia.bind(md);md.getUserMedia=function(c){
var full=!!(c&&c.audio&&c.video);
if(full&&window.__NUTRA_LAST_FULL__){
window.__NUTRA_LAST_FULL__.getTracks().forEach(function(t){if(!inUse(t)){try{t.stop();}catch(e){}}});
window.__NUTRA_LAST_FULL__=null;}
try{if(c&&c.audio===true)c=Object.assign({},c,{audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}});
if(c&&c.video){var v=c.video===true?{}:Object.assign({},c.video);
if(!v.facingMode&&!v.deviceId)v.facingMode=window.__NUTRA_FACING__;
if(!v.width)v.width={ideal:640};if(!v.height)v.height={ideal:480};
if(!v.frameRate)v.frameRate={ideal:24,max:24};
c=Object.assign({},c,{video:v});}}catch(e){}
return g(c).then(function(s){
if(full){window.__NUTRA_LAST_FULL__=s;
s.getAudioTracks().forEach(function(t){t.enabled=true;});}
return s;});};}
var st=document.createElement('style');
st.textContent='html.nutra-back-cam video[style*="scaleX(-1)"]{transform:none !important}';
(document.head||document.documentElement).appendChild(st);
})();
''';

/// Switches the live call between the front and back camera. Reports back
/// through `NutraCallBridge` as `flip:ok:<user|environment>` or
/// `flip:error:<reason>` (reasons: `not-ready`, `single`, `unavailable`, or a
/// browser error message).
const String videoCallFlipCameraJs = r'''
(async function(){
var post=function(m){try{NutraCallBridge.postMessage(m);}catch(e){}};
try{
var md=navigator.mediaDevices;
if(!md||!md.getUserMedia){post('flip:error:unavailable');return;}
try{var devs=await md.enumerateDevices();
if(devs.filter(function(d){return d.kind==='videoinput';}).length<2){post('flip:error:single');return;}}catch(e){}
var cur=window.__NUTRA_FACING__||'user';
var next=cur==='environment'?'user':'environment';
var senders=[];
(window.__NUTRA_PCS__||[]).forEach(function(pc){
if(pc.signalingState==='closed'||pc.connectionState==='closed')return;
pc.getSenders().forEach(function(s){if(s.track&&s.track.kind==='video')senders.push(s);});});
var old=senders.length?senders[0].track:null;
if(!old&&window.__LOCAL_STREAM__)old=window.__LOCAL_STREAM__.getVideoTracks()[0]||null;
if(!old||old.readyState!=='live'){post('flip:error:not-ready');return;}
var streams=[];
[window.__LOCAL_STREAM__].concat(Array.prototype.map.call(document.querySelectorAll('video'),function(v){return v.srcObject;})).forEach(function(s){
if(s&&s.getVideoTracks&&streams.indexOf(s)===-1&&s.getVideoTracks().indexOf(old)!==-1)streams.push(s);});
var enabled=old.enabled;
var open=function(mode,exact){return md.getUserMedia({audio:false,video:{facingMode:exact?{exact:mode}:mode}});};
old.stop();
var stream=null,ok=true;
try{stream=await open(next,true);}catch(e){try{stream=await open(next,false);}catch(e2){stream=null;}}
if(!stream){ok=false;stream=await open(cur,false);}
var nt=stream.getVideoTracks()[0];nt.enabled=enabled;
for(var i=0;i<senders.length;i++){var s=senders[i];
if(s.track===old||!s.track||s.track.readyState==='ended'){try{await s.replaceTrack(nt);}catch(e){}}}
streams.forEach(function(s){try{s.removeTrack(old);s.addTrack(nt);}catch(e){}});
document.querySelectorAll('video').forEach(function(v){
if(streams.indexOf(v.srcObject)!==-1){var so=v.srcObject;v.srcObject=null;v.srcObject=so;
if(v.play)v.play().catch(function(){});}});
if(ok){window.__NUTRA_FACING__=next;
document.documentElement.classList.toggle('nutra-back-cam',next==='environment');}
post(ok?'flip:ok:'+next:'flip:error:unavailable');
}catch(e){post('flip:error:'+((e&&e.message)||e));}
})();
''';
