/* Inter-robot messages: a VM running mayhem/harnesses/msg_vm.bzz (listener, stigmergy, swarm) gets one
 * incoming message and buzzvm_process_inmsgs() dispatches it (broadcast, vstig put/query, swarm, neighbor
 * list...). Input: 2 bytes sender robot id, then the payload (payload[0] is the message type). */
#include <stdlib.h>
#include <string.h>
#include <buzz/buzzvm.h>
#include <buzz/buzzinmsg.h>
#include <buzz/buzzmsg.h>
#include "msg_vm_bcode.h"

static int log_noop(buzzvm_t vm) { return buzzvm_ret0(vm); }

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
   if(size < 3) return -1;  /* a payload always carries its type byte (buzzvm_process_inmsgs reads payload[0]) */
   uint16_t rid = (uint16_t)(data[0] | (data[1] << 8));
   buzzvm_t vm = buzzvm_new(1);
   buzzvm_set_bcode(vm, msg_vm_bcode, msg_vm_bcode_len);
   if(vm->state != BUZZVM_STATE_READY) { buzzvm_destroy(&vm); return 0; }
   /* the `log` hook bzzrun registers; scripts call it */
   buzzvm_pushs(vm, buzzvm_string_register(vm, "log", 1));
   buzzvm_pushcc(vm, buzzvm_function_register(vm, log_noop));
   buzzvm_gstore(vm);
   buzzvm_execute_script(vm);
   buzzvm_function_call(vm, "init", 0);
   buzzinmsg_queue_append(vm, rid, buzzmsg_payload_frombuffer(data + 2, (uint32_t)(size - 2)));
   buzzvm_process_inmsgs(vm);
   buzzvm_function_call(vm, "step", 0);
   buzzvm_destroy(&vm);
   return 0;
}
