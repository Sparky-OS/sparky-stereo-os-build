/* SPDX-License-Identifier: MIT */
/* SPDX-FileCopyrightText: 2026 Daniel Campos Ramos */
/* The adapter's multiview fields, both directions: every public mode with nine flag sets (108 rows), then four rows for
 * the shape of PipeWire 1.6.12's conversion code (lists split into separate formats, a size choice expanded into one
 * structure per size, a range given with its preferred value first, a stepped range with its step). */
#include <gst/video/video.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/builder.h>
#include "gstpipewireformat.h"
#include <stdio.h>

static unsigned total, failures;

static void row (const char *name, gboolean good)
{
  printf ("case=%s expected=0 found=%u\n", name, !good);
  total++;
  failures += !good;
}

static gboolean pod_fields (const struct spa_pod *pod, int mode, unsigned flags, unsigned views)
{
  struct spa_video_info_raw f = { 0 };
  return spa_format_video_raw_parse (pod, &f) >= 0 && f.multiview_mode == mode && f.multiview_flags == flags
      && f.views == views;
}

static gboolean caps_fields (const GstStructure *s, const char *mode, unsigned flags, int views)
{
  const GValue *v = gst_structure_get_value (s, "multiview-flags");
  int n = 0;
  return g_strcmp0 (gst_structure_get_string (s, "multiview-mode"), mode) == 0 && v
      && gst_value_get_flagset_flags (v) == flags && gst_value_get_flagset_mask (v) == G_MAXUINT
      && gst_structure_get_int (s, "views", &n) && n == views;
}

static void grid (void)
{
  GEnumClass *modes = g_type_class_ref (GST_TYPE_VIDEO_MULTIVIEW_MODE);
  const unsigned flags[] = { 0, 1, 2, 4, 8, 16, 1 << 14, 1 << 15, 0xc01f };
  for (unsigned i = 0; i < modes->n_values; i++) {
    int mode = modes->values[i].value;
    if (mode < 0)
      continue;
    for (unsigned j = 0; j < G_N_ELEMENTS (flags); j++) {
      const char *name = gst_video_multiview_mode_to_caps_string (mode);
      GstCaps *caps = gst_caps_new_simple ("video/x-raw", "format", G_TYPE_STRING, "RGBA", "width", G_TYPE_INT, 320,
          "height", G_TYPE_INT, 120, "framerate", GST_TYPE_FRACTION, 30, 1, "views", G_TYPE_INT, 2,
          "multiview-mode", G_TYPE_STRING, name, "multiview-flags", GST_TYPE_VIDEO_MULTIVIEW_FLAGSET, flags[j],
          G_MAXUINT, NULL);
      GPtrArray *pods = gst_caps_to_format_all (caps);
      gboolean good = pods->len == 1 && pod_fields (pods->pdata[0], mode, flags[j], 2);
      GstCaps *back = pods->len ? gst_caps_from_format (pods->pdata[0]) : NULL;
      good = good && back && gst_caps_get_size (back) == 1
          && caps_fields (gst_caps_get_structure (back, 0), name, flags[j], 2);
      char label[96];
      snprintf (label, sizeof label, "mode=%s,flags=%u", name, flags[j]);
      row (label, good);
      if (back)
        gst_caps_unref (back);
      g_ptr_array_unref (pods);
      gst_caps_unref (caps);
    }
  }
  g_type_class_unref (modes);
}

/* 1.6.12 normalizes the caps first: a list of modes becomes one format per mode, in the caps' order. */
static void list_split (void)
{
  GstCaps *caps = gst_caps_from_string ("video/x-raw,format=RGBA,width=320,height=120,framerate=30/1,views=2,"
      "multiview-mode={side-by-side,top-bottom},multiview-flags=(GstVideoMultiviewFlagsSet)0:ffffffff");
  GPtrArray *pods = gst_caps_to_format_all (caps);
  row ("list-split", pods->len == 2 && pod_fields (pods->pdata[0], SPA_VIDEO_MULTIVIEW_MODE_SIDE_BY_SIDE, 0, 2)
      && pod_fields (pods->pdata[1], SPA_VIDEO_MULTIVIEW_MODE_TOP_BOTTOM, 0, 2));
  g_ptr_array_unref (pods);
  gst_caps_unref (caps);
}

/* 1.6.12 turns a choice of sizes into one structure per size: each keeps the multiview fields. */
static void size_enum (void)
{
  uint8_t data[1024];
  struct spa_pod_builder b = SPA_POD_BUILDER_INIT (data, sizeof data);
  struct spa_rectangle small = SPA_RECTANGLE (640, 240), large = SPA_RECTANGLE (1280, 480);
  struct spa_fraction rate = SPA_FRACTION (30, 1);
  struct spa_pod *pod = spa_pod_builder_add_object (&b, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat,
      SPA_FORMAT_mediaType, SPA_POD_Id (SPA_MEDIA_TYPE_video), SPA_FORMAT_mediaSubtype, SPA_POD_Id (SPA_MEDIA_SUBTYPE_raw),
      SPA_FORMAT_VIDEO_format, SPA_POD_Id (SPA_VIDEO_FORMAT_RGBA),
      SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_ENUM_Rectangle (3, &large, &small, &large),
      SPA_FORMAT_VIDEO_framerate, SPA_POD_Fraction (&rate),
      SPA_FORMAT_VIDEO_multiviewMode, SPA_POD_Id (SPA_VIDEO_MULTIVIEW_MODE_SIDE_BY_SIDE),
      SPA_FORMAT_VIDEO_multiviewFlags, SPA_POD_Id (SPA_VIDEO_MULTIVIEW_FLAGS_NONE),
      SPA_FORMAT_VIDEO_views, SPA_POD_Int (2));
  GstCaps *caps = gst_caps_from_format (pod);
  gboolean good = caps && gst_caps_get_size (caps) == 2;
  for (unsigned i = 0; good && i < 2; i++)
    good = caps_fields (gst_caps_get_structure (caps, i), "side-by-side", 0, 2);
  row ("size-enum", good);
  if (caps)
    gst_caps_unref (caps);
}

/* 1.6.12 gives a range with the source's preferred value first: views = { 2, [1, 2] }. */
static void views_preferred (void)
{
  uint8_t data[1024];
  struct spa_pod_builder b = SPA_POD_BUILDER_INIT (data, sizeof data);
  struct spa_rectangle size = SPA_RECTANGLE (1280, 480);
  struct spa_pod *pod = spa_pod_builder_add_object (&b, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat,
      SPA_FORMAT_mediaType, SPA_POD_Id (SPA_MEDIA_TYPE_video), SPA_FORMAT_mediaSubtype, SPA_POD_Id (SPA_MEDIA_SUBTYPE_raw),
      SPA_FORMAT_VIDEO_format, SPA_POD_Id (SPA_VIDEO_FORMAT_RGBA), SPA_FORMAT_VIDEO_size, SPA_POD_Rectangle (&size),
      SPA_FORMAT_VIDEO_multiviewMode, SPA_POD_Id (SPA_VIDEO_MULTIVIEW_MODE_SIDE_BY_SIDE),
      SPA_FORMAT_VIDEO_views, SPA_POD_CHOICE_RANGE_Int (2, 1, 2));
  GstCaps *caps = gst_caps_from_format (pod);
  const GValue *v = caps ? gst_structure_get_value (gst_caps_get_structure (caps, 0), "views") : NULL;
  gboolean good = v && GST_VALUE_HOLDS_LIST (v) && gst_value_list_get_size (v) == 2
      && G_VALUE_HOLDS_INT (gst_value_list_get_value (v, 0)) && g_value_get_int (gst_value_list_get_value (v, 0)) == 2
      && GST_VALUE_HOLDS_INT_RANGE (gst_value_list_get_value (v, 1))
      && gst_value_get_int_range_min (gst_value_list_get_value (v, 1)) == 1
      && gst_value_get_int_range_max (gst_value_list_get_value (v, 1)) == 2;
  row ("views-preferred", good);
  if (caps)
    gst_caps_unref (caps);
}

/* 1.6.12 reads a range's step as its fourth value: views = [2, 4, 2] becomes a Step choice 2, 2, 4, 2. */
static void views_step (void)
{
  GstCaps *caps = gst_caps_from_string ("video/x-raw,format=RGBA,width=1280,height=480,framerate=30/1,"
      "multiview-mode=side-by-side,views=(int)[2,4,2]");
  GPtrArray *pods = gst_caps_to_format_all (caps);
  gboolean good = pods->len == 1;
  if (good) {
    const struct spa_pod_prop *p = spa_pod_find_prop (pods->pdata[0], NULL, SPA_FORMAT_VIDEO_views);
    uint32_t n = 0, choice = 0;
    const struct spa_pod *v = p ? spa_pod_get_values (&p->value, &n, &choice) : NULL;
    const int32_t *ints = v ? SPA_POD_BODY (v) : NULL;
    good = v && v->type == SPA_TYPE_Int && choice == SPA_CHOICE_Step && n == 4 && ints[0] == 2 && ints[1] == 2
        && ints[2] == 4 && ints[3] == 2;
  }
  row ("views-step", good);
  g_ptr_array_unref (pods);
  gst_caps_unref (caps);
}

int main (int argc, char **argv)
{
  gst_init (&argc, &argv);
  grid ();
  list_split ();
  size_enum ();
  views_preferred ();
  views_step ();
  printf ("rows=%u failures=%u\n", total, failures);
  return failures ? 1 : 0;
}
