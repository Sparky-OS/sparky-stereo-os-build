#include <linux/module.h>
#include <linux/skbuff.h>
#include <net/mac80211.h>
#define DEF(sym, val) asm volatile("\n.ascii \"->" #sym " %0\"" : : "i" (val))
void mt1019_offsets(void);
void mt1019_offsets(void)
{
	DEF(skb_cb, offsetof(struct sk_buff, cb));
	DEF(skb_data, offsetof(struct sk_buff, data));
	DEF(rx_flag, offsetof(struct ieee80211_rx_status, flag));
	DEF(rx_band, offsetof(struct ieee80211_rx_status, band));
	DEF(rx_signal, offsetof(struct ieee80211_rx_status, signal));
	DEF(rx_chains, offsetof(struct ieee80211_rx_status, chains));
	DEF(rx_chain_signal, offsetof(struct ieee80211_rx_status, chain_signal));
	DEF(rx_rate_idx, offsetof(struct ieee80211_rx_status, rate_idx));
	DEF(sta_addr, offsetof(struct ieee80211_sta, addr));
	DEF(bss_conf_addr, offsetof(struct ieee80211_bss_conf, addr));
	DEF(link_sta_addr, offsetof(struct ieee80211_link_sta, addr));
}
MODULE_LICENSE("GPL");
