import 'dart:js_interop';

@JS('Function')
external JSFunction _function(JSString body);
JSObject fixture() =>
    _function(
          '''
const access=new EventTarget(); access.inputs=new Map();
function port(id,name) {
 const p=new EventTarget(); p.id=id;p.name=name;p.state='connected';p.connection='closed';p.opens=0;
 p.open=()=>{p.opens++;p.connection='open';return Promise.resolve(p)};
 p.close=()=>{p.connection='closed';return Promise.resolve(p)};return p;
}
access.inputs.set('daw',port('daw','MIDIIN2 (Launchkey Mini MK3)'));
access.inputs.set('notes',port('notes','Launchkey Mini MK3'));
return {access, emit(id,bytes){access.inputs.get(id).dispatchEvent(new MIDIMessageEvent('midimessage',{data:new Uint8Array(bytes)}))},
 replace(){access.inputs.get('notes').state='disconnected';access.dispatchEvent(new Event('statechange'));
 access.inputs.set('notes',port('notes','Launchkey Mini MK3'));access.dispatchEvent(new Event('statechange'));},
 close(){const p=access.inputs.get('notes');p.connection='closed';access.dispatchEvent(new Event('statechange'));},
 opens(){return access.inputs.get('notes').opens},
};
'''
              .toJS,
        ).callAsFunction()
        as JSObject;
