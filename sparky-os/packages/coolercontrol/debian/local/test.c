// SPDX-License-Identifier: GPL-3.0-or-later
#define TEST_HELPER
#include "session.c"
#include <assert.h>

int main(void) {
    (void)call;
    (void)xml;
    unsigned char data[PACKET+1];
    memset(data, 'a', sizeof data);
    memcpy(data, "111987", 6);
    for (size_t i = 8; i < 101; i += 3) data[i] = ':';
    assert(valid(data, PACKET));
    assert(!valid(data, PACKET-1) && !valid(data, PACKET+1));
    for (size_t i = 0; i < PACKET; i++) {
        unsigned char old = data[i];
        data[i] = 0;
        assert(!valid(data, PACKET));
        data[i] = old;
    }
    memcpy(data, "099999", 6);
    assert(!valid(data, PACKET));
    guint32 uid;
    assert(!owner(NULL, "org.example.Impostor", &uid));
    assert(!owner(NULL, NULL, &uid));
    assert(!root_peer(-1));
    int pair[2];
    assert(!socketpair(AF_UNIX, SOCK_STREAM, 0, pair));
    assert(root_peer(pair[0]) == (geteuid() == 0));
    close(pair[0]);
    close(pair[1]);
    return 0;
}
