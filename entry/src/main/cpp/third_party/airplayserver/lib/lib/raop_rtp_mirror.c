//
// Created by Administrator on 2019/1/29/029.
//

#include "raop_rtp_mirror.h"

#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <assert.h>
#include <errno.h>

#include "raop.h"
#include "netutils.h"
#include "compat.h"
#include "logger.h"
#include "byteutils.h"
#include "mirror_buffer.h"
#include "stream.h"

#ifdef WIN32
#include <WinSock2.h>
#include <time.h>
#include <windows.h> 
#endif // WIN32


struct h264codec_s {
    unsigned char compatibility;
    short lengthofPPS;
    short lengthofSPS;
    unsigned char level;
    unsigned char numberOfPPS;
    unsigned char* picture_parameter_set;
    unsigned char profile_high;
    unsigned char reserved3andSPS;
    unsigned char reserved6andNAL;
    unsigned char* sequence;
    unsigned char version;
};

struct raop_rtp_mirror_s {
    logger_t *logger;
    raop_callbacks_t callbacks;

    /* Buffer to handle all resends */
    mirror_buffer_t *buffer;

    raop_rtp_mirror_t *mirror;
    /* Remote address as sockaddr */
    struct sockaddr_storage remote_saddr;
    socklen_t remote_saddr_len;
	const char remoteName[128];
	const char remoteDeviceId[128];

    /* MUTEX LOCKED VARIABLES START */
    /* These variables only edited mutex locked */
    int running;
    int joined;
    int stop_in_progress;

    int flush;
    thread_handle_t thread_mirror;
    thread_handle_t thread_time;
    // For thread_mirror exit unexpeced.
    thread_handle_t thread_exit_exception;
    mutex_handle_t run_mutex;

    mutex_handle_t time_mutex;
    cond_handle_t time_cond;
    /* MUTEX LOCKED VARIABLES END */
    int mirror_data_sock, mirror_time_sock;

    unsigned short mirror_data_lport;
    unsigned short mirror_timing_rport;
    unsigned short mirror_timing_lport;
};

static int
raop_rtp_parse_remote(raop_rtp_mirror_t *raop_rtp_mirror, const unsigned char *remote, int remotelen)
{
    char current[25];
    int family;
    int ret;
    assert(raop_rtp_mirror);
    if (remotelen == 4) {
        family = AF_INET;
    } else if (remotelen == 16) {
        family = AF_INET6;
    } else {
        return -1;
    }
    memset(current, 0, sizeof(current));
    sprintf(current, "%d.%d.%d.%d", remote[0], remote[1], remote[2], remote[3]);
    logger_log(raop_rtp_mirror->logger, LOGGER_DEBUG, "raop_rtp_parse_remote ip = %s", current);
    ret = netutils_parse_address(family, current,
                                 &raop_rtp_mirror->remote_saddr,
                                 sizeof(raop_rtp_mirror->remote_saddr));
    if (ret < 0) {
        return -1;
    }
    raop_rtp_mirror->remote_saddr_len = ret;
    return 0;
}

#define NO_FLUSH (-42)
raop_rtp_mirror_t *raop_rtp_mirror_init(logger_t *logger, raop_callbacks_t *callbacks, const unsigned char *remote, int remotelen,
	                                    const char* remoteName, const char* remoteDeviceId,
                                        const unsigned char *aeskey, const unsigned char *ecdh_secret, unsigned short timing_rport)
{
    raop_rtp_mirror_t *raop_rtp_mirror;

    assert(logger);
    assert(callbacks);

    raop_rtp_mirror = calloc(1, sizeof(raop_rtp_mirror_t));
    if (!raop_rtp_mirror) {
        return NULL;
    }
    raop_rtp_mirror->logger = logger;
    raop_rtp_mirror->mirror_timing_rport = timing_rport;

    memcpy(&raop_rtp_mirror->callbacks, callbacks, sizeof(raop_callbacks_t));
    raop_rtp_mirror->buffer = mirror_buffer_init(logger, aeskey, ecdh_secret);
    if (!raop_rtp_mirror->buffer) {
        free(raop_rtp_mirror);
        return NULL;
    }
    if (raop_rtp_parse_remote(raop_rtp_mirror, remote, remotelen) < 0) {
        free(raop_rtp_mirror);
        return NULL;
    }
	memset(raop_rtp_mirror->remoteName, 0, 128);
	memset(raop_rtp_mirror->remoteDeviceId, 0, 128);
	if (remoteName != NULL) {
		strncpy(raop_rtp_mirror->remoteName, remoteName, min(128, strlen(remoteName)));
	}
	if (remoteDeviceId != NULL) {
		strncpy(raop_rtp_mirror->remoteDeviceId, remoteDeviceId, min(128, strlen(remoteDeviceId)));
	}

    raop_rtp_mirror->running = 0;
    raop_rtp_mirror->joined = 1;
    raop_rtp_mirror->stop_in_progress = 0;
    raop_rtp_mirror->flush = NO_FLUSH;

    MUTEX_CREATE(raop_rtp_mirror->run_mutex);
    MUTEX_CREATE(raop_rtp_mirror->time_mutex);
    COND_CREATE(raop_rtp_mirror->time_cond);
    return raop_rtp_mirror;
}

void
raop_rtp_init_mirror_aes(raop_rtp_mirror_t *raop_rtp_mirror, uint64_t streamConnectionID)
{
    mirror_buffer_init_aes(raop_rtp_mirror->buffer, streamConnectionID);
}

/**
 * ntp
 */
static THREAD_RETVAL
raop_rtp_mirror_thread_time(void *arg)
{
    raop_rtp_mirror_t *raop_rtp_mirror = arg;
    assert(raop_rtp_mirror);
    struct sockaddr_storage saddr;
    socklen_t saddrlen;
    unsigned char packet[128];

    /* NTP 时间同步：收到 iPhone 的请求后立即按标准 NTP Mode=4 回包。
     * 原实现每收一包后在 time_cond 上阻塞等待 1 秒（回包频率被压到约 1Hz）、
     * Origin(24..31) 恒为 0（iPhone 无法配对请求而丢弃应答）、且时间基准错误，
     * 导致时钟同步无法建立、iPhone 发出首帧后停止推流。 */
    while (1) {
        MUTEX_LOCK(raop_rtp_mirror->run_mutex);
        if (!raop_rtp_mirror->running) {
            MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
            break;
        }
        MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);

        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(raop_rtp_mirror->mirror_time_sock, &rfds);
        struct timeval tv;
        tv.tv_sec = 0;
        tv.tv_usec = 10000; /* 10ms：空闲不占 CPU，停止时也能快速退出 join */
        int ret = select(raop_rtp_mirror->mirror_time_sock + 1, &rfds, NULL, NULL, &tv);
        if (ret < 0) {
            if (errno == EINTR) continue;
            sleepms(5);
            continue;
        }
        if (ret == 0) continue;

        saddrlen = sizeof(saddr);
        ssize_t packetlen = recvfrom(raop_rtp_mirror->mirror_time_sock, (char *)packet,
                                     sizeof(packet), 0, (struct sockaddr *)&saddr, &saddrlen);
        uint64_t recv_us = now_us();
        if (packetlen < 48) continue;

        unsigned char time[48];
        memset(time, 0, sizeof(time));
        time[0] = (unsigned char)((packet[0] & 0x38) | 0x24); /* LI 保留, VN=4, Mode=4 server */
        time[1] = 2;      /* Stratum */
        time[2] = packet[2]; /* Poll */
        time[3] = (unsigned char)(-16); /* Precision (~15us) */
                byteutils_put_timeStamp(time, 16, recv_us); /* Reference Timestamp */
        /* Origin Timestamp = 请求包的 Transmit Timestamp（原样回显供对端配对） */
        memcpy(time + 24, packet + 40, 8);
        /* Receive Timestamp = 本地收到请求的时刻 */
        byteutils_put_timeStamp(time, 32, recv_us);
        /* Transmit Timestamp = 本地发出应答的时刻 */
        byteutils_put_timeStamp(time, 40, now_us());

        struct sockaddr_storage dest;
        memcpy(&dest, &raop_rtp_mirror->remote_saddr, sizeof(dest));
        struct sockaddr_in *addr = (struct sockaddr_in *)&dest;
        addr->sin_port = htons(raop_rtp_mirror->mirror_timing_rport);
        sendto(raop_rtp_mirror->mirror_time_sock, (char *)time, sizeof(time), 0,
               (struct sockaddr *)&dest, raop_rtp_mirror->remote_saddr_len);
    }
    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exiting UDP raop_rtp_mirror_thread_time thread");
    return 0;
}

//#define DUMP_H264

static THREAD_RETVAL
raop_exception_thread(void* arg)
{
    raop_rtp_mirror_t* raop_rtp_mirror = arg;
    raop_rtp_mirror_stop(raop_rtp_mirror);
    return 0;
}

#define RAOP_PACKET_LEN 32768
/**
 * mirror
 */
static THREAD_RETVAL
raop_rtp_mirror_thread(void *arg)
{
    raop_rtp_mirror_t *raop_rtp_mirror = arg;
    int stream_fd = -1;
    unsigned char packet[128];
    memset(packet, 0 , 128);
    unsigned int readstart = 0;
    uint64_t pts_base = 0;
    uint64_t pts = 0;
    assert(raop_rtp_mirror);

    int exceptionExit = 0;
#define MIRROR_MAX_BODY_SIZE (32 * 1024 * 1024)
    /* header 与 body 分段跨迭代累积：任何一次短读/超时都不会丢字节或错位的边界。 */
    unsigned int hdr_read = 0;
    unsigned char *body_buf = NULL;
    int body_size = 0;
    int body_read = 0;
    int body_type = 0;
    unsigned char body_type_hi = 0;
    short body_option = 0;
    uint64_t body_ntp = 0;

    while (1) {
        fd_set rfds;
        struct timeval tv;
        int nfds, ret;
        MUTEX_LOCK(raop_rtp_mirror->run_mutex);
        if (!raop_rtp_mirror->running) {
            MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
            break;
        }
        MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);

        if (stream_fd != -1 && body_buf == NULL && hdr_read == 128) {
            /* 上一个 header 已读满但尚未进入 body 读取：不应到达（防御复位） */
            hdr_read = 0;
        }

        /* body 未读完时优先继续读 body（socket 已有剩余数据，直接 recv 即可） */
        if (body_buf == NULL) {
            tv.tv_sec = 0;
            tv.tv_usec = 2000;
            FD_ZERO(&rfds);
            if (stream_fd == -1) {
                FD_SET(raop_rtp_mirror->mirror_data_sock, &rfds);
                nfds = raop_rtp_mirror->mirror_data_sock + 1;
            } else {
                FD_SET(stream_fd, &rfds);
                nfds = stream_fd + 1;
            }
            ret = select(nfds, &rfds, NULL, NULL, &tv);
            if (ret == 0) continue;
            if (ret < 0) {
                if (errno == EINTR) continue;
                logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Error in select %d", errno);
                exceptionExit = 1;
                break;
            }
        }

        if (stream_fd == -1) {
            if (!FD_ISSET(raop_rtp_mirror->mirror_data_sock, &rfds)) continue;
            struct sockaddr_storage saddr;
            socklen_t saddrlen = sizeof(saddr);
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Accepting client");
            stream_fd = accept(raop_rtp_mirror->mirror_data_sock, (struct sockaddr *)&saddr, &saddrlen);
            if (stream_fd == -1) {
                logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Error in accept %d", errno);
                exceptionExit = 1;
                break;
            }
            /* 200ms 接收超时：保证 recv 不会在 stop 关闭 listener 时永久阻塞，
             * 从而让 raop_rtp_mirror_stop 的 THREAD_JOIN 不再卡死（卡顿/假死根因之一）。 */
            struct timeval rto;
            rto.tv_sec = 0;
            rto.tv_usec = 200000;
            setsockopt(stream_fd, SOL_SOCKET, SO_RCVTIMEO, (char *)&rto, sizeof(rto));
            int one = 1;
            setsockopt(stream_fd, SOL_SOCKET, SO_KEEPALIVE, (char *)&one, sizeof(one));
            hdr_read = 0;
        }

        /* ① 读满 128 字节 header（短读保留进度继续等后续字节） */
        while (body_buf == NULL && hdr_read < 128) {
            ret = (int)recv(stream_fd, (char *)(packet + hdr_read), 128 - hdr_read, 0);
            if (ret > 0) {
                hdr_read += (unsigned int)ret;
                continue;
            }
            if (ret == 0) {
                logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "TCP socket closed");
                exceptionExit = 1;
                break;
            }
            if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
                MUTEX_LOCK(raop_rtp_mirror->run_mutex);
                int still_running = raop_rtp_mirror->running;
                MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
                if (!still_running) break;
                continue;
            }
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Error in header recv %d", errno);
            exceptionExit = 1;
            break;
        }
        if (exceptionExit || !raop_rtp_mirror->running) {
            if (!raop_rtp_mirror->running) { exceptionExit = 0; break; }
            break;
        }

        if (body_buf == NULL && hdr_read == 128) {
            body_size = byteutils_get_int(packet, 0);
            body_type_hi = packet[4];
            body_type = (short)(byteutils_get_short(packet, 4) & 0xff);
            body_option = byteutils_get_short(packet, 6);
            body_ntp = byteutils_get_long(packet, 8);
            if (body_size < 0 || body_size > MIRROR_MAX_BODY_SIZE) {
                logger_log(raop_rtp_mirror->logger, LOGGER_ERR,
                           "raop_rtp_mirror invalid payload size %d, dropping connection", body_size);
                exceptionExit = 1;
                break;
            }
            body_buf = (unsigned char *)malloc((size_t)(body_size > 0 ? body_size : 1));
            if (body_buf == NULL) {
                logger_log(raop_rtp_mirror->logger, LOGGER_ERR, "raop_rtp_mirror body malloc failed");
                exceptionExit = 1;
                break;
            }
            body_read = 0;
            hdr_read = 0;
        }

        /* ② 读满 body_size 字节 payload */
        while (body_buf != NULL && body_read < body_size) {
            ret = (int)recv(stream_fd, (char *)(body_buf + body_read), body_size - body_read, 0);
            if (ret > 0) {
                body_read += ret;
                continue;
            }
            if (ret == 0) {
                logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "TCP socket closed during body");
                exceptionExit = 1;
                break;
            }
            if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) {
                MUTEX_LOCK(raop_rtp_mirror->run_mutex);
                int still_running = raop_rtp_mirror->running;
                MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
                if (!still_running) break;
                continue;
            }
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Error in body recv %d", errno);
            exceptionExit = 1;
            break;
        }
        if (exceptionExit || body_buf == NULL || body_read < body_size) {
            if (body_buf != NULL) { free(body_buf); body_buf = NULL; }
            body_read = 0; body_size = 0;
            if (!raop_rtp_mirror->running) exceptionExit = 0;
            break;
        }

        /* ③ body 已完整消费：处理或安全丢弃，字节流始终保持对齐 */
        if (body_type == 0) {
            uint64_t payloadntp = body_ntp;
            if (pts_base == 0) {
                pts_base = ntptopts(payloadntp);
            } else {
                pts = ntptopts(payloadntp) - pts_base;
            }
            unsigned char *payload_in = body_buf;
            unsigned char *payload = (unsigned char *)malloc((size_t)(body_size > 0 ? body_size : 1));
            body_buf = NULL; /* 所有权交给 payload_in，下方统一释放 */
            if (payload != NULL) {
                mirror_buffer_decrypt(raop_rtp_mirror->buffer, payload_in, payload, body_size);
                int nalu_size = 0;
                int nalu_num = 0;
                int valid_data = 1;
                while (nalu_size < body_size) {
                    if (nalu_size + 4 > body_size) { valid_data = 0; break; }
                    int nc_len = ((int)(unsigned char)payload[nalu_size + 0] << 24)
                               | ((int)(unsigned char)payload[nalu_size + 1] << 16)
                               | ((int)(unsigned char)payload[nalu_size + 2] << 8)
                               | ((int)(unsigned char)payload[nalu_size + 3]);
                    if (nc_len <= 0 || nc_len > body_size - nalu_size - 4) {
                        valid_data = 0;
                        break;
                    }
                    payload[nalu_size + 0] = 0;
                    payload[nalu_size + 1] = 0;
                    payload[nalu_size + 2] = 0;
                    payload[nalu_size + 3] = 1;
                    int nal_off = nalu_size + 4;
                    if (nal_off < body_size && (payload[nal_off] & 0x80) != 0) {
                        valid_data = 0;
                        break;
                    }
                    nalu_size += nc_len + 4;
                    nalu_num++;
                }
                if (!valid_data || nalu_num == 0) {
                    logger_log(raop_rtp_mirror->logger, LOGGER_WARNING,
                               "raop_rtp_mirror drop invalid encrypted frame (size=%d)", body_size);
                } else {
                    h264_decode_struct h264_data;
                    h264_data.data_len = body_size;
                    h264_data.data = payload;
                    h264_data.frame_type = 1;
                    h264_data.pts = pts;
                    raop_rtp_mirror->callbacks.video_process(raop_rtp_mirror->callbacks.cls, &h264_data, raop_rtp_mirror->remoteName, raop_rtp_mirror->remoteDeviceId);
                }
            }
            free(payload);
            free(payload_in);
        } else if ((body_type & 255) == 1) {
            /* SPS/PPS 配置包（未加密）。严格边界校验 AVCDecoderConfigurationRecord，
             * 原实现 PPS 长度公式错误且缺少 payloadsize 校验，易读越界或产出残缺参数集。 */
            unsigned char *payload = body_buf;
            body_buf = NULL;
            if (body_size >= 11 && body_type_hi == 0x01) {
                int lengthofSPS = (((payload[6] & 255) << 8) + (payload[7] & 255));
                if (lengthofSPS > 0 && 8 + lengthofSPS + 3 <= body_size) {
                    int pps_count_off = 8 + lengthofSPS;
                    int lengthofPPS = ((payload[pps_count_off + 1] & 255) << 8) | (payload[pps_count_off + 2] & 255);
                    int pps_data_off = pps_count_off + 3;
                    if (lengthofPPS > 0 && pps_data_off + lengthofPPS <= body_size) {
                        int sps_pps_len = lengthofSPS + lengthofPPS + 8;
                        if (sps_pps_len < 102400) {
                            unsigned char *sps_pps = (unsigned char *)malloc((size_t)sps_pps_len);
                            if (sps_pps != NULL) {
                                sps_pps[0] = 0; sps_pps[1] = 0; sps_pps[2] = 0; sps_pps[3] = 1;
                                memcpy(sps_pps + 4, payload + 8, (size_t)lengthofSPS);
                                sps_pps[lengthofSPS + 4] = 0;
                                sps_pps[lengthofSPS + 5] = 0;
                                sps_pps[lengthofSPS + 6] = 0;
                                sps_pps[lengthofSPS + 7] = 1;
                                memcpy(sps_pps + lengthofSPS + 8, payload + pps_data_off, (size_t)lengthofPPS);
                                h264_decode_struct h264_data;
                                h264_data.data_len = sps_pps_len;
                                h264_data.data = sps_pps;
                                h264_data.frame_type = 0;
                                h264_data.pts = 0;
                                raop_rtp_mirror->callbacks.video_process(raop_rtp_mirror->callbacks.cls, &h264_data, raop_rtp_mirror->remoteName, raop_rtp_mirror->remoteDeviceId);
                                free(sps_pps);
                            }
                        }
                    } else {
                        logger_log(raop_rtp_mirror->logger, LOGGER_WARNING,
                                   "raop_rtp_mirror skip bad PPS bounds (pps=%d, size=%d)", lengthofPPS, body_size);
                    }
                } else {
                    logger_log(raop_rtp_mirror->logger, LOGGER_WARNING,
                               "raop_rtp_mirror skip bad SPS bounds (sps=%d, size=%d)", lengthofSPS, body_size);
                }
            }
            free(payload);
        } else {
            /* 0x02 心跳、0x05 streaming report 及其它类型：body 已完整读取，直接丢弃。 */
            free(body_buf);
            body_buf = NULL;
        }
        body_read = 0;
        body_size = 0;
        memset(packet, 0, 128);
    }

    if (body_buf != NULL) free(body_buf);
    (void)body_option;

    /* Close the stream file descriptor */
    if (stream_fd != -1) {
        closesocket(stream_fd);
    }
    /* 正常停机（running==0）退出循环时不触发 exception 线程，避免与 raop_rtp_mirror_stop 交叉 join 死锁 */
    if (exceptionExit && !raop_rtp_mirror->running) {
        exceptionExit = 0;
    }
    if (exceptionExit) {
        if (raop_rtp_mirror->thread_exit_exception != NULL) {
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exiting exception thread[1]");
            THREAD_JOIN(raop_rtp_mirror->thread_exit_exception);
            raop_rtp_mirror->thread_exit_exception = NULL;
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exception thread exit[1]");
        }
        THREAD_CREATE(raop_rtp_mirror->thread_exit_exception, raop_exception_thread, raop_rtp_mirror);
    }
    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exiting TCP raop_rtp_mirror_thread thread");
#ifdef DUMP_H264
    fclose(file);
    fclose(file_source);
    fclose(file_len);
#endif
    return 0;
}

void
raop_rtp_start_mirror(raop_rtp_mirror_t *raop_rtp_mirror, int use_udp, unsigned short mirror_timing_rport, unsigned short * mirror_timing_lport,
                      unsigned short *mirror_data_lport)
{
    int use_ipv6 = 0;

    assert(raop_rtp_mirror);

    MUTEX_LOCK(raop_rtp_mirror->run_mutex);
    if (raop_rtp_mirror->running || !raop_rtp_mirror->joined || raop_rtp_mirror->stop_in_progress) {
        MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
        return;
    }

    //raop_rtp_mirror->mirror_timing_rport = mirror_timing_rport;
    if (raop_rtp_mirror->remote_saddr.ss_family == AF_INET6) {
        use_ipv6 = 1;
    }
    use_ipv6 = 0;
    if (raop_rtp_init_mirror_sockets(raop_rtp_mirror, use_ipv6) < 0) {
        logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Initializing sockets failed");
        MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
        return;
    }
    if (mirror_timing_lport) *mirror_timing_lport = raop_rtp_mirror->mirror_timing_lport;
    if (mirror_data_lport) *mirror_data_lport = raop_rtp_mirror->mirror_data_lport;

    /* Create the thread and initialize running values */
    raop_rtp_mirror->running = 1;
    raop_rtp_mirror->joined = 0;

    THREAD_CREATE(raop_rtp_mirror->thread_mirror, raop_rtp_mirror_thread, raop_rtp_mirror);
    THREAD_CREATE(raop_rtp_mirror->thread_time, raop_rtp_mirror_thread_time, raop_rtp_mirror);
    MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);

    if (raop_rtp_mirror->callbacks.connected != NULL) {
        raop_rtp_mirror->callbacks.connected(raop_rtp_mirror->callbacks.cls, raop_rtp_mirror->remoteName, raop_rtp_mirror->remoteDeviceId);
    }
}

void raop_rtp_mirror_stop(raop_rtp_mirror_t *raop_rtp_mirror) {
    int mirror_data_sock;
    int mirror_time_sock;

    assert(raop_rtp_mirror);
    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Stopping raop rtp mirror");

    /* A TCP close and RTSP TEARDOWN can race. Only one caller may close and
     * join the worker threads; duplicate and re-entrant stops return. */
    MUTEX_LOCK(raop_rtp_mirror->run_mutex);
    if (raop_rtp_mirror->joined || raop_rtp_mirror->stop_in_progress) {
        MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
        return;
    }
    raop_rtp_mirror->stop_in_progress = 1;
    raop_rtp_mirror->running = 0;
    mirror_data_sock = raop_rtp_mirror->mirror_data_sock;
    mirror_time_sock = raop_rtp_mirror->mirror_time_sock;
    MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);

    /* Keep the shared descriptors valid until the workers have left FD_SET,
     * but close local snapshots to wake any pending socket operation. */
    if (mirror_data_sock != -1) {
        closesocket(mirror_data_sock);
    }
    if (mirror_time_sock != -1) {
        closesocket(mirror_time_sock);
    }

#ifndef WIN32
    MUTEX_LOCK(raop_rtp_mirror->time_mutex);
#endif // !WIN32
    COND_SIGNAL(raop_rtp_mirror->time_cond);
#ifndef WIN32
    MUTEX_UNLOCK(raop_rtp_mirror->time_mutex);
#endif // !WIN32

    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Join mirror thread");
    THREAD_JOIN(raop_rtp_mirror->thread_mirror);

    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Join mirror time thread");
    THREAD_JOIN(raop_rtp_mirror->thread_time);

    if (raop_rtp_mirror->callbacks.disconnected != NULL) {
        raop_rtp_mirror->callbacks.disconnected(raop_rtp_mirror->callbacks.cls, raop_rtp_mirror->remoteName, raop_rtp_mirror->remoteDeviceId);
    }
    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Raop rtp mirror stopped");

    /* Publish completion only after callbacks and logging finish. Destroy waits
     * for this state before releasing the object. */
    MUTEX_LOCK(raop_rtp_mirror->run_mutex);
    raop_rtp_mirror->mirror_data_sock = -1;
    raop_rtp_mirror->mirror_time_sock = -1;
    raop_rtp_mirror->joined = 1;
    raop_rtp_mirror->stop_in_progress = 0;
    MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
}

void raop_rtp_mirror_destroy(raop_rtp_mirror_t *raop_rtp_mirror) {
    if (raop_rtp_mirror) {
        int stop_complete = 0;

        raop_rtp_mirror_stop(raop_rtp_mirror);

        /* stop() deliberately returns for a duplicate caller. Destruction must
         * wait for the owner to finish using the object. */
        while (!stop_complete) {
            MUTEX_LOCK(raop_rtp_mirror->run_mutex);
            stop_complete = raop_rtp_mirror->joined;
            MUTEX_UNLOCK(raop_rtp_mirror->run_mutex);
            if (!stop_complete) {
                sleepms(1);
            }
        }

        if (raop_rtp_mirror->thread_exit_exception) {
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exiting exception thread");
            THREAD_JOIN(raop_rtp_mirror->thread_exit_exception);
            raop_rtp_mirror->thread_exit_exception = NULL;
            logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Exception thread exit");
        }
        MUTEX_DESTROY(raop_rtp_mirror->run_mutex);
        MUTEX_DESTROY(raop_rtp_mirror->time_mutex);
        COND_DESTROY(raop_rtp_mirror->time_cond);
        mirror_buffer_destroy(raop_rtp_mirror->buffer);
        free(raop_rtp_mirror);
    }
}

static int
raop_rtp_init_mirror_sockets(raop_rtp_mirror_t *raop_rtp_mirror, int use_ipv6)
{
    int dsock = -1, tsock = -1;
    unsigned short tport = 0, dport = 0;

    assert(raop_rtp_mirror);

    dsock = netutils_init_socket(&dport, use_ipv6, 0);
    tsock = netutils_init_socket(&tport, use_ipv6, 1);
    if (dsock == -1 || tsock == -1) {
        goto sockets_cleanup;
    }

    /* Listen to the data socket if using TCP */
    if (listen(dsock, 1) < 0)
        goto sockets_cleanup;


    /* Set socket descriptors */
    raop_rtp_mirror->mirror_data_sock = dsock;
    raop_rtp_mirror->mirror_time_sock = tsock;

    /* Set port values */
    raop_rtp_mirror->mirror_data_lport = dport;
    raop_rtp_mirror->mirror_timing_lport = tport;

    logger_log(raop_rtp_mirror->logger, LOGGER_INFO, "Mirror data port: %d, timing port: ", dport, tport);

    return 0;

    sockets_cleanup:
    if (tsock != -1) closesocket(tsock);
    if (dsock != -1) closesocket(dsock);
    return -1;
}
