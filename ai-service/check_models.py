import json, time, torch, timm, joblib

for n in ["skin", "chest", "eye"]:
    m = json.load(open(f"models/{n}/{n}_meta.json"))
    net = timm.create_model(m["arch"], pretrained=False, num_classes=len(m["classes"]))
    net.load_state_dict(torch.load(f"models/{n}/{n}_model.pt", map_location="cpu"))
    net.eval()
    x = torch.randn(1, 3, m["img_size"], m["img_size"])
    t = time.time()
    with torch.no_grad():
        out = net(x)
    print(n, "OK", tuple(out.shape), f"{time.time()-t:.2f}s")

for n in ["diabetes", "heart"]:
    b = joblib.load(f"models/risk/{n}_model.joblib")
    print(n, "OK", b["features"])