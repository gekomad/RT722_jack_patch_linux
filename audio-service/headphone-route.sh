#!/usr/bin/env bash
set -u
export LC_ALL=C

sink_prefix=alsa_output.pci-0000_00_1f.3-platform-sof_sdw.HiFi__
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/headphone-route"
jack_routed="$state_dir/jack-routed"
speaker_muted="$state_dir/speaker-muted"
mkdir -p "$state_dir" || exit 1

route_audio() {
  local jack sinks sink_id sink_name speaker='' headphones='' speaker_id='' headphones_id=''
  local default target mute streams input_id current_sink

  jack=$(amixer -c sofsoundwire cget "iface=CARD,name='Headphone Jack'") || return
  sinks=$(pactl list short sinks) || return
  while read -r sink_id sink_name _; do
    case "$sink_name" in
      "${sink_prefix}Speaker__sink"|"${sink_prefix}hw_sofsoundwire_2__sink")
        speaker=$sink_name; speaker_id=$sink_id ;;
      "${sink_prefix}Headphones__sink"|"${sink_prefix}hw_sofsoundwire__sink")
        headphones=$sink_name; headphones_id=$sink_id ;;
    esac
  done <<< "$sinks"
  [[ -n "$speaker_id" && -n "$headphones_id" ]] || return

  case "$jack" in
    *': values=on')
      [[ -f "$jack_routed" ]] || touch "$jack_routed" || return
      mute=$(pactl get-sink-mute "$speaker") || return
      if [[ "$mute" == 'Mute: no' ]]; then
        # Remember only a mute applied by this service, including across logins.
        touch "$speaker_muted" || return
        pactl set-sink-mute "$speaker" 1 || return
      fi
      target=$headphones
      ;;
    *': values=off')
      [[ -f "$jack_routed" || -f "$speaker_muted" ]] || return
      if [[ -f "$speaker_muted" ]]; then
        pactl set-sink-mute "$speaker" 0 || return
        rm -f "$speaker_muted" || return
      fi
      target=$speaker
      ;;
    *) return ;;
  esac

  default=$(pactl get-default-sink) || return
  if [[ "$target" == "$headphones" && "$default" != "$headphones" ]]; then
    pactl set-default-sink "$headphones" || return
  elif [[ "$target" == "$speaker" && ( "$default" == "$headphones" || "$default" == "$speaker" ) ]]; then
    pactl set-default-sink "$speaker" || return
  fi

  streams=$(pactl list short sink-inputs) || return
  while read -r input_id current_sink _; do
    [[ "$input_id" =~ ^[0-9]+$ ]] || continue
    if [[ "$target" == "$headphones" && "$current_sink" != "$headphones_id" ]]; then
      pactl move-sink-input "$input_id" "$headphones" 2>/dev/null
    elif [[ "$target" == "$speaker" && "$current_sink" == "$headphones_id" ]]; then
      pactl move-sink-input "$input_id" "$speaker" 2>/dev/null
    fi
  done <<< "$streams"
  if [[ "$target" == "$speaker" ]]; then
    rm -f "$jack_routed"
  fi
}

while true; do
  route_audio
  sleep 1
done
