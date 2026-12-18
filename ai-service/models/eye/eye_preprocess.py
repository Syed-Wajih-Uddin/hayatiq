
import cv2, numpy as np
SIZE = 320
def crop_black(img, tol=7):
    g = cv2.cvtColor(img, cv2.COLOR_RGB2GRAY); m = g > tol
    if m.sum() == 0: return img
    ys, xs = np.where(m); return img[ys.min():ys.max()+1, xs.min():xs.max()+1]
def preprocess_fundus(rgb):   # rgb uint8 HxWx3 -> rgb uint8 SIZExSIZE
    img = crop_black(rgb); img = cv2.resize(img, (SIZE, SIZE))
    return cv2.addWeighted(img, 4, cv2.GaussianBlur(img, (0, 0), SIZE / 30), -4, 128)
