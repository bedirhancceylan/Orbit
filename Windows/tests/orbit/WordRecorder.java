package orbit;

import java.awt.*;
import java.awt.font.*;
import java.awt.geom.*;
import java.awt.image.*;
import java.awt.image.renderable.RenderableImage;
import java.text.AttributedCharacterIterator;
import java.util.*;
import java.util.List;

/** Paints like the graphics it stands for and remembers every word with its place. */
final class WordRecorder extends Graphics2D {
    /** Where the ink of a text lies, and how much of it the clip lets through. That can be nothing. */
    record Word(String text,Font font,Rectangle2D ink,Rectangle2D shown,double alpha){
        boolean cut(){return ink.getWidth()-shown.getWidth()>1.2||ink.getHeight()-shown.getHeight()>1.2;}
    }
    private final Graphics2D g;
    final List<Word> words;
    /** The round plates of buttons and fields. */
    final List<Rectangle2D> plates;
    WordRecorder(Graphics2D g){this(g,new ArrayList<>(),new ArrayList<>());}
    private WordRecorder(Graphics2D g,List<Word> words,List<Rectangle2D> plates){this.g=g;this.words=words;this.plates=plates;}
    private void note(String text,double x,double y){
        if(text==null||text.isBlank())return;
        var ink=getFont().createGlyphVector(getFontRenderContext(),text).getVisualBounds();
        ink.setRect(ink.getX()+x,ink.getY()+y,ink.getWidth(),ink.getHeight());
        var place=g.getTransform().createTransformedShape(ink).getBounds2D();
        Shape clip=g.getClip();
        var shown=clip==null?place:place.createIntersection(g.getTransform().createTransformedShape(clip).getBounds2D());
        if(shown.getWidth()<=0||shown.getHeight()<=0)shown=new Rectangle2D.Double(place.getX(),place.getY(),0,0);
        double alpha=getColor().getAlpha()/255d*(g.getComposite() instanceof AlphaComposite c?c.getAlpha():1);
        if(!place.isEmpty())words.add(new Word(text,getFont(),place,shown,alpha));
    }
    @Override public Graphics create(){return new WordRecorder((Graphics2D)g.create(),words,plates);}
    @Override public void drawString(String s,int x,int y){note(s,x,y);g.drawString(s,x,y);}
    @Override public void drawString(String s,float x,float y){note(s,x,y);g.drawString(s,x,y);}
    @Override public void drawString(AttributedCharacterIterator s,int x,int y){drawString(s,(float)x,(float)y);}
    @Override public void drawString(AttributedCharacterIterator s,float x,float y){
        var text=new StringBuilder();for(char c=s.first();c!=AttributedCharacterIterator.DONE;c=s.next())text.append(c);
        note(text.toString(),x,y);g.drawString(s,x,y);
    }
    @Override public void drawChars(char[] data,int from,int count,int x,int y){drawString(new String(data,from,count),x,y);}
    @Override public void drawGlyphVector(GlyphVector v,float x,float y){g.drawGlyphVector(v,x,y);}
    @Override public void translate(int x,int y){g.translate(x,y);}
    @Override public Color getColor(){return g.getColor();}
    @Override public void setColor(Color c){g.setColor(c);}
    @Override public void setPaintMode(){g.setPaintMode();}
    @Override public void setXORMode(Color c){g.setXORMode(c);}
    @Override public Font getFont(){return g.getFont();}
    @Override public void setFont(Font f){g.setFont(f);}
    @Override public FontMetrics getFontMetrics(Font f){return g.getFontMetrics(f);}
    @Override public Rectangle getClipBounds(){return g.getClipBounds();}
    @Override public void clipRect(int x,int y,int w,int h){g.clipRect(x,y,w,h);}
    @Override public void setClip(int x,int y,int w,int h){g.setClip(x,y,w,h);}
    @Override public Shape getClip(){return g.getClip();}
    @Override public void setClip(Shape s){g.setClip(s);}
    @Override public void copyArea(int x,int y,int w,int h,int dx,int dy){g.copyArea(x,y,w,h,dx,dy);}
    @Override public void drawLine(int a,int b,int c,int d){g.drawLine(a,b,c,d);}
    @Override public void fillRect(int x,int y,int w,int h){g.fillRect(x,y,w,h);}
    @Override public void clearRect(int x,int y,int w,int h){g.clearRect(x,y,w,h);}
    @Override public void drawRoundRect(int x,int y,int w,int h,int a,int b){g.drawRoundRect(x,y,w,h,a,b);}
    @Override public void fillRoundRect(int x,int y,int w,int h,int a,int b){
        if(getColor().getAlpha()>100)plates.add(g.getTransform().createTransformedShape(new Rectangle(x,y,w,h)).getBounds2D());
        g.fillRoundRect(x,y,w,h,a,b);
    }
    @Override public void drawOval(int x,int y,int w,int h){g.drawOval(x,y,w,h);}
    @Override public void fillOval(int x,int y,int w,int h){g.fillOval(x,y,w,h);}
    @Override public void drawArc(int x,int y,int w,int h,int a,int b){g.drawArc(x,y,w,h,a,b);}
    @Override public void fillArc(int x,int y,int w,int h,int a,int b){g.fillArc(x,y,w,h,a,b);}
    @Override public void drawPolyline(int[] x,int[] y,int n){g.drawPolyline(x,y,n);}
    @Override public void drawPolygon(int[] x,int[] y,int n){g.drawPolygon(x,y,n);}
    @Override public void fillPolygon(int[] x,int[] y,int n){g.fillPolygon(x,y,n);}
    @Override public boolean drawImage(Image i,int x,int y,ImageObserver o){return g.drawImage(i,x,y,o);}
    @Override public boolean drawImage(Image i,int x,int y,int w,int h,ImageObserver o){return g.drawImage(i,x,y,w,h,o);}
    @Override public boolean drawImage(Image i,int x,int y,Color c,ImageObserver o){return g.drawImage(i,x,y,c,o);}
    @Override public boolean drawImage(Image i,int x,int y,int w,int h,Color c,ImageObserver o){return g.drawImage(i,x,y,w,h,c,o);}
    @Override public boolean drawImage(Image i,int a,int b,int c,int d,int e,int f,int h,int j,ImageObserver o){return g.drawImage(i,a,b,c,d,e,f,h,j,o);}
    @Override public boolean drawImage(Image i,int a,int b,int c,int d,int e,int f,int h,int j,Color k,ImageObserver o){return g.drawImage(i,a,b,c,d,e,f,h,j,k,o);}
    @Override public void dispose(){g.dispose();}
    @Override public void draw(Shape s){g.draw(s);}
    @Override public boolean drawImage(Image i,AffineTransform t,ImageObserver o){return g.drawImage(i,t,o);}
    @Override public void drawImage(BufferedImage i,BufferedImageOp op,int x,int y){g.drawImage(i,op,x,y);}
    @Override public void drawRenderedImage(RenderedImage i,AffineTransform t){g.drawRenderedImage(i,t);}
    @Override public void drawRenderableImage(RenderableImage i,AffineTransform t){g.drawRenderableImage(i,t);}
    @Override public void fill(Shape s){g.fill(s);}
    @Override public boolean hit(Rectangle r,Shape s,boolean stroke){return g.hit(r,s,stroke);}
    @Override public GraphicsConfiguration getDeviceConfiguration(){return g.getDeviceConfiguration();}
    @Override public void setComposite(Composite c){g.setComposite(c);}
    @Override public void setPaint(Paint p){g.setPaint(p);}
    @Override public void setStroke(Stroke s){g.setStroke(s);}
    @Override public void setRenderingHint(RenderingHints.Key k,Object v){g.setRenderingHint(k,v);}
    @Override public Object getRenderingHint(RenderingHints.Key k){return g.getRenderingHint(k);}
    @Override public void setRenderingHints(Map<?,?> h){g.setRenderingHints(h);}
    @Override public void addRenderingHints(Map<?,?> h){g.addRenderingHints(h);}
    @Override public RenderingHints getRenderingHints(){return g.getRenderingHints();}
    @Override public void translate(double x,double y){g.translate(x,y);}
    @Override public void rotate(double a){g.rotate(a);}
    @Override public void rotate(double a,double x,double y){g.rotate(a,x,y);}
    @Override public void scale(double x,double y){g.scale(x,y);}
    @Override public void shear(double x,double y){g.shear(x,y);}
    @Override public void transform(AffineTransform t){g.transform(t);}
    @Override public void setTransform(AffineTransform t){g.setTransform(t);}
    @Override public AffineTransform getTransform(){return g.getTransform();}
    @Override public Paint getPaint(){return g.getPaint();}
    @Override public Composite getComposite(){return g.getComposite();}
    @Override public void setBackground(Color c){g.setBackground(c);}
    @Override public Color getBackground(){return g.getBackground();}
    @Override public Stroke getStroke(){return g.getStroke();}
    @Override public void clip(Shape s){g.clip(s);}
    @Override public FontRenderContext getFontRenderContext(){return g.getFontRenderContext();}
}
